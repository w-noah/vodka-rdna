//! Loop tail duplication (`LARP_LOOP_TAILS`): copies side-entered join tails
//! inside natural loops into each of their predecessors so downstream CFG
//! structurizers see clean per-path control flow instead of path-id state
//! machines around loop back edges.
//!
//! Inspired by the `TAILS` pass documented for RDNA `StructurizeCFG` regressions,
//! implemented natively for `vodka-rdna` with `allocateRayQuery` (opcode 178)
//! exclusion, dead-terminator cleanup for [`Module::live`], and `skip_empty_edges`
//! / `single_latches` ordering.

use super::{
    Attr, Block, FxHashMap, Inst, MdDef, Module, Op, Term, Ty, TypeDef, V, for_each_operand,
    map_operands, successors,
};

/// A side-entered join block inside a loop eligible to be copied into its predecessors.
#[derive(Debug)]
struct TailCandidate {
    block: usize,
    /// Phis, body instructions, and terminator counted toward the growth budget.
    lines: usize,
    /// Reachable predecessor blocks of `block`, deduplicated in RPO order.
    preds: Vec<usize>,
    /// True when any value defined in `block` is read outside its immediate successor phis.
    read_below: bool,
}

/// Cap program growth to at most +1/4 (+25%) of initial reachable lines.
const TAILS_GROWTH: usize = 4;

/// Maximum number of tail blocks duplicated per shader.
const TAILS_ROUNDS: usize = 1024;

/// `dx.op` numeric opcodes that must remain at a single convergent control-flow point
/// or yield an unmergeable token/handle (`allocateRayQuery` = 178 returns `i32` in DXIL
/// even though its result is an opaque ray-query handle).
fn is_shared_dx_opcode(k: i64) -> bool {
    matches!(
        k,
        60 | 61
            | 64
            | 80
            | 81
            | 83..=86
            | 110..=123
            | 165..=168
            | 173..=175
            | 178
            | 222
            | 244..=246
            | 255
    )
}

impl Module {
    /// Returns true if instruction `i` has cross-lane, derivative, barrier, or
    /// unmergeable handle semantics that forbid duplicating it across predecessors.
    fn is_non_duplicable(&self, i: u32) -> bool {
        let Op::Call(f, args) = &self.insts[i as usize].op else {
            return false;
        };
        let func = &self.funcs[*f as usize];
        let Some(name) = func.name.strip_prefix("dx.op.") else {
            return true;
        };
        func.attr == Some(Attr::NoDuplicate)
            || ["wave", "quad", "deriv", "barrier", "calculateLOD", "allocateRayQuery"]
                .iter()
                .any(|prefix| name.starts_with(prefix))
            || args
                .first()
                .and_then(|&a| self.int_value(a))
                .is_none_or(is_shared_dx_opcode)
    }

    /// Whether a value of type `ty` may legally be joined by a DXIL `phi` node.
    fn is_phi_joinable(&self, ty: Ty) -> bool {
        matches!(
            self.types[ty.0 as usize],
            TypeDef::Int(_) | TypeDef::Float | TypeDef::Double
        )
    }

    /// `LARP_LOOP_TAILS`: duplicates side-entered join tails inside natural loops
    /// into each predecessor, smallest first, enforcing an all-or-nothing 1/8 size
    /// growth budget ([`TAILS_GROWTH`]) and [`TAILS_ROUNDS`] cap.
    ///
    /// Preserves loop headers, loop nesting, CFG reducibility, and cross-lane
    /// semantics. Returns the number of duplicated blocks (or `0` on rollback).
    pub(crate) fn duplicate_loop_tails(&mut self) -> usize {
        let mut budget = None;
        let mut snapshot: Option<(Vec<Inst>, Vec<Block>, usize)> = None;
        let mut copied = 0;

        loop {
            let (lines, candidates) = self.find_tail_candidates();
            if candidates.is_empty() {
                return copied;
            }
            let budget = *budget.get_or_insert(lines + lines / TAILS_GROWTH);
            let next = candidates
                .into_iter()
                .find(|c| {
                    let delta = c.lines.saturating_mul(c.preds.len() - 1);
                    lines.saturating_add(delta) <= budget
                })
                .filter(|_| copied < TAILS_ROUNDS);

            let Some(cand) = next else {
                if let Some((insts, blocks, saved_consts)) = snapshot {
                    self.insts = insts;
                    self.blocks = blocks;
                    for c in self.consts.drain(saved_consts..) {
                        self.const_ids.remove(&c);
                    }
                }
                return 0;
            };

            if snapshot.is_none() {
                snapshot = Some((self.insts.clone(), self.blocks.clone(), self.consts.len()));
            }
            self.copy_tail_into_predecessors(&cand);
            copied += 1;
        }
    }

    /// Returns reachable program line count and eligible side-entered loop tail blocks
    /// sorted by `(lines, rpo_order)`.
    fn find_tail_candidates(&self) -> (usize, Vec<TailCandidate>) {
        const NONE: usize = usize::MAX;
        let n = self.blocks.len();
        if n == 0 {
            return (0, Vec::new());
        }

        let (rpo, preds, idom) = self.analyze();
        let succs = |b: usize| successors(self.blocks[b].term);
        let block_lines = |b: usize| self.blocks[b].phis.len() + self.blocks[b].body.len() + 1;
        let lines: usize = rpo.iter().map(|&b| block_lines(b)).sum();

        let mut rpo_num = vec![NONE; n];
        for (idx, &b) in rpo.iter().enumerate() {
            rpo_num[b] = idx;
        }

        // Dominator tree Euler tour for O(1) dominance queries.
        let mut dom_kids = vec![Vec::new(); n];
        for &b in &rpo[1..] {
            dom_kids[idom[b]].push(b);
        }
        let (mut enter, mut leave) = (vec![0usize; n], vec![0usize; n]);
        let mut clock = 1usize;
        let mut stack = vec![(0usize, 0usize)];
        while let Some(top) = stack.last_mut() {
            let (b, k) = *top;
            if let Some(&child) = dom_kids[b].get(k) {
                top.1 += 1;
                enter[child] = clock;
                clock += 1;
                stack.push((child, 0));
            } else {
                leave[b] = clock;
                clock += 1;
                stack.pop();
            }
        }
        let dominates = |a: usize, b: usize| enter[a] <= enter[b] && leave[b] <= leave[a];

        // Classify back edges; bail out immediately on irreducible CFGs.
        let mut header = vec![false; n];
        let mut latch = vec![false; n];
        let mut latches = vec![Vec::new(); n];
        for &b in &rpo {
            for &s in succs(b).iter() {
                if dominates(s, b) {
                    header[s] = true;
                    latch[b] = true;
                    latches[s].push(b);
                } else if rpo_num[s] <= rpo_num[b] {
                    return (lines, Vec::new());
                }
            }
        }
        if !header.contains(&true) {
            return (lines, Vec::new());
        }

        // Mark natural loops outer-to-inner so `inner[x]` tracks the innermost loop
        // and `outer[h]` links to its enclosing header.
        let mut inner = vec![NONE; n];
        let mut outer = vec![NONE; n];
        let mut seen = vec![NONE; n];
        for &h in rpo.iter().filter(|&&h| header[h]) {
            outer[h] = inner[h];
            seen[h] = h;
            inner[h] = h;
            let mut work = latches[h].clone();
            while let Some(x) = work.pop() {
                if seen[x] != h {
                    seen[x] = h;
                    inner[x] = h;
                    work.extend(&preds[x]);
                }
            }
        }
        let within = |x: usize, target_loop: usize| {
            let mut cur = inner[x];
            while cur != NONE {
                if cur == target_loop {
                    return true;
                }
                cur = outer[cur];
            }
            false
        };

        // Immediate post-dominators via reverse-CFG Cooper-Harvey-Kennedy from synthetic `exit = n`.
        let exit = n;
        let ends: Vec<usize> = rpo
            .iter()
            .copied()
            .filter(|&b| succs(b).is_empty())
            .collect();
        let mut back_rpo = Vec::new();
        let mut reached = vec![false; n + 1];
        reached[exit] = true;
        let mut rstack = vec![(exit, 0usize)];
        while let Some(top) = rstack.last_mut() {
            let (x, k) = *top;
            top.1 += 1;
            let next = if x == exit {
                ends.get(k)
            } else {
                preds[x].get(k)
            };
            match next {
                Some(&p) if !reached[p] => {
                    reached[p] = true;
                    rstack.push((p, 0));
                }
                Some(_) => {}
                None => {
                    back_rpo.push(x);
                    rstack.pop();
                }
            }
        }
        back_rpo.reverse();
        let mut post_rnum = vec![NONE; n + 1];
        for (idx, &x) in back_rpo.iter().enumerate() {
            post_rnum[x] = idx;
        }
        let mut ipdom = vec![NONE; n + 1];
        ipdom[exit] = exit;
        let mut changed = true;
        while changed {
            changed = false;
            for &b in &back_rpo[1..] {
                let s = succs(b);
                let to_exit = [exit];
                let outs: &[usize] = if s.is_empty() { &to_exit } else { &s };
                let mut new_ipdom = NONE;
                for &p in outs {
                    if ipdom[p] == NONE {
                        continue;
                    }
                    new_ipdom = if new_ipdom == NONE {
                        p
                    } else {
                        let (mut x, mut y) = (p, new_ipdom);
                        while x != y {
                            while post_rnum[x] > post_rnum[y] {
                                x = ipdom[x];
                            }
                            while post_rnum[y] > post_rnum[x] {
                                y = ipdom[y];
                            }
                        }
                        x
                    };
                }
                if new_ipdom != ipdom[b] {
                    ipdom[b] = new_ipdom;
                    changed = true;
                }
            }
        }

        // Preserve single-predecessor empty latches folded by `Module::write`.
        let is_folded_latch = |s: usize, e: usize| {
            let blk = &self.blocks[e];
            latch[e] && blk.phis.is_empty() && blk.body.is_empty() && preds[e] == [s]
        };
        let is_eligible_in_loop = |s: usize| {
            let l = inner[s];
            s != 0
                && l != NONE
                && !header[s]
                && !latch[s]
                && succs(s)
                    .iter()
                    .all(|&t| within(t, l) && !is_folded_latch(s, t))
                && preds[s].iter().all(|&p| inner[p] == l)
        };

        // Detect blocks inside a branch's forward region that also have a predecessor
        // from outside that branch's region (side-entered tail-merged joins).
        let mut region = vec![NONE; n];
        let mut checked = vec![false; n];
        let mut found = Vec::new();
        let mut members = Vec::new();
        let mut dfs = Vec::new();
        for &b in &rpo {
            let Some(Term::CondBr(_, t, f)) = self.blocks[b].term else {
                continue;
            };
            let pd = ipdom[b];
            if t == f || inner[b] == NONE || pd == NONE || pd == exit || inner[pd] != inner[b] {
                continue;
            }
            members.clear();
            dfs.clear();
            dfs.extend([t, f].into_iter().filter(|&s| !dominates(s, b)));
            while let Some(x) = dfs.pop() {
                if x == pd || x == b || region[x] == b {
                    continue;
                }
                region[x] = b;
                members.push(x);
                dfs.extend(succs(x).iter().copied().filter(|&s| !dominates(s, x)));
            }
            for &x in &members {
                if !checked[x] && preds[x].iter().any(|&p| p != b && region[p] != b) {
                    checked[x] = true;
                    if is_eligible_in_loop(x) {
                        found.push(x);
                    }
                }
            }
        }
        if found.is_empty() {
            return (lines, Vec::new());
        }

        // Check downstream value uses and reject unjoinable escaping types or intra-block phi cycles.
        let mut def_block = vec![NONE; self.insts.len()];
        for &b in &rpo {
            for &i in self.blocks[b].phis.iter().chain(&self.blocks[b].body) {
                def_block[i as usize] = b;
            }
        }
        let defined_in = |v: V| match v {
            V::Inst(i) => Some(def_block[i as usize]).filter(|&d| d != NONE),
            _ => None,
        };

        let mut escapes = vec![false; n];
        let mut read_below = vec![false; n];
        for &u in &rpo {
            let blk = &self.blocks[u];
            for &p in &blk.phis {
                if let Op::Phi(incoming) = &self.insts[p as usize].op {
                    for &(v, from) in incoming {
                        if let Some(d) = defined_in(v)
                            && (from != d || d == u)
                        {
                            read_below[d] = true;
                            escapes[d] |= d == u || !self.is_phi_joinable(self.type_of(v));
                        }
                    }
                }
            }
            for &i in &blk.body {
                for_each_operand(&self.insts[i as usize].op, |v| {
                    if let Some(d) = defined_in(v)
                        && d != u
                    {
                        read_below[d] = true;
                        escapes[d] |= !self.is_phi_joinable(self.type_of(v));
                    }
                });
            }
            if let Some(Term::CondBr(c, ..)) = blk.term
                && let Some(d) = defined_in(c)
                && d != u
            {
                read_below[d] = true;
                escapes[d] |= !self.is_phi_joinable(self.type_of(c));
            }
        }
        for md in &self.mds {
            if let MdDef::Value(_, v) = md
                && let Some(d) = defined_in(*v)
            {
                escapes[d] = true;
            }
        }

        found.retain(|&s| {
            let blk = &self.blocks[s];
            !escapes[s]
                && blk.phis.iter().all(|&p| {
                    matches!(
                        &self.insts[p as usize].op,
                        Op::Phi(incoming)
                            if preds[s].iter().all(|q| incoming.iter().any(|x| x.1 == *q))
                    )
                })
                && !blk.body.iter().any(|&i| self.is_non_duplicable(i))
        });

        let mut out: Vec<TailCandidate> = found
            .into_iter()
            .filter_map(|s| {
                let mut from = Vec::new();
                for &p in &preds[s] {
                    if !from.contains(&p) {
                        from.push(p);
                    }
                }
                (from.len() > 1).then(|| TailCandidate {
                    block: s,
                    lines: block_lines(s),
                    preds: from,
                    read_below: read_below[s],
                })
            })
            .collect();
        out.sort_by_key(|c| (c.lines, rpo_num[c.block]));
        (lines, out)
    }

    /// Duplicates `cand.block` into each predecessor edge, leaving the original
    /// block empty and unreachable (with a neutral `Term::Ret` so `Module::live`
    /// never keeps orphaned conditions alive).
    fn copy_tail_into_predecessors(&mut self, cand: &TailCandidate) {
        let b = cand.block;
        let phis = std::mem::take(&mut self.blocks[b].phis);
        let body = std::mem::take(&mut self.blocks[b].body);
        let term = self.blocks[b].term;
        self.blocks[b].term = Some(Term::Ret);

        let mut copies: Vec<(usize, FxHashMap<u32, V>)> = Vec::with_capacity(cand.preds.len());
        for &q in &cand.preds {
            let mut map: FxHashMap<u32, V> = FxHashMap::default();
            for &p in &phis {
                if let Op::Phi(incoming) = &self.insts[p as usize].op
                    && let Some(&(v, _)) = incoming.iter().find(|x| x.1 == q)
                {
                    map.insert(p, v);
                }
            }
            let target = match self.blocks[q].term {
                Some(Term::Br(t)) if t == b => q,
                Some(Term::CondBr(c, t, f)) => {
                    let nb = self.new_block();
                    let redirect = |x: usize| if x == b { nb } else { x };
                    self.blocks[q].term = Some(Term::CondBr(c, redirect(t), redirect(f)));
                    nb
                }
                _ => unreachable!("predecessor edge missing branch to tail block"),
            };
            let mapped = |map: &FxHashMap<u32, V>, v: V| match v {
                V::Inst(i) => map.get(&i).copied().unwrap_or(v),
                _ => v,
            };
            for &i in &body {
                let mut op = self.insts[i as usize].op.clone();
                map_operands(&mut op, |v| *v = mapped(&map, *v));
                let ty = self.insts[i as usize].ty;
                let new_id = self.insts.len() as u32;
                self.insts.push(Inst { ty, op });
                self.blocks[target].body.push(new_id);
                map.insert(i, V::Inst(new_id));
            }
            self.blocks[target].term = match term {
                Some(Term::CondBr(c, t, f)) => Some(Term::CondBr(mapped(&map, c), t, f)),
                other => other,
            };
            copies.push((target, map));
        }

        // Update immediate successors' phis: replace `(v, b)` with each `(mapped_v, target)`.
        let mut targets: Vec<usize> = successors(term).to_vec();
        targets.dedup();
        for t in targets {
            for k in 0..self.blocks[t].phis.len() {
                let p = self.blocks[t].phis[k] as usize;
                let Op::Phi(incoming) = &self.insts[p].op else {
                    continue;
                };
                let mut joined = Vec::with_capacity(incoming.len() + copies.len());
                for &(v, from) in incoming {
                    if from != b {
                        joined.push((v, from));
                        continue;
                    }
                    for (target, map) in &copies {
                        let v = match v {
                            V::Inst(i) => map.get(&i).copied().unwrap_or(v),
                            _ => v,
                        };
                        joined.push((v, *target));
                    }
                }
                self.insts[p].op = Op::Phi(joined);
            }
        }

        if cand.read_below {
            let olds: Vec<u32> = phis.iter().chain(&body).copied().collect();
            self.reconstruct_ssa(&olds, &copies);
        }
    }

    /// Braun et al. SSA reconstruction + trivial phi elimination for values defined
    /// in a duplicated tail block that are read downstream beyond immediate successor phis.
    fn reconstruct_ssa(&mut self, olds: &[u32], copies: &[(usize, FxHashMap<u32, V>)]) {
        enum UseSite {
            Join(u32, usize),
            Body(u32),
            Branch,
        }

        let index: FxHashMap<u32, usize> = olds.iter().enumerate().map(|(k, &i)| (i, k)).collect();
        let old_idx = |v: V| match v {
            V::Inst(i) => index.get(&i).copied(),
            _ => None,
        };

        let (rpo, preds, _) = self.analyze();
        let mut reads: Vec<Vec<(usize, UseSite)>> = (0..olds.len()).map(|_| Vec::new()).collect();
        for &u in &rpo {
            let blk = &self.blocks[u];
            for &p in &blk.phis {
                if let Op::Phi(incoming) = &self.insts[p as usize].op {
                    for (k, &(v, _)) in incoming.iter().enumerate() {
                        if let Some(o) = old_idx(v) {
                            reads[o].push((u, UseSite::Join(p, k)));
                        }
                    }
                }
            }
            for &i in &blk.body {
                for_each_operand(&self.insts[i as usize].op, |v| {
                    if let Some(o) = old_idx(v) {
                        reads[o].push((u, UseSite::Body(i)));
                    }
                });
            }
            if let Some(Term::CondBr(c, ..)) = blk.term
                && let Some(o) = old_idx(c)
            {
                reads[o].push((u, UseSite::Branch));
            }
        }

        let copy_at: FxHashMap<usize, usize> =
            copies.iter().enumerate().map(|(k, c)| (c.0, k)).collect();
        let n = self.blocks.len();

        for (o, uses) in reads.into_iter().enumerate() {
            if uses.is_empty() {
                continue;
            }
            let v = olds[o];
            let ty = self.insts[v as usize].ty;
            let undef = self.undef(ty);

            let mut join: Vec<Option<u32>> = vec![None; n];
            let mut visited = vec![false; n];
            let mut work = Vec::new();
            for (u, at) in &uses {
                match at {
                    UseSite::Join(p, k) => {
                        if let Op::Phi(incoming) = &self.insts[*p as usize].op {
                            let from = incoming[*k].1;
                            if !copy_at.contains_key(&from) {
                                work.push(from);
                            }
                        }
                    }
                    UseSite::Body(_) | UseSite::Branch => work.push(*u),
                }
            }

            let mut joins = Vec::new();
            while let Some(x) = work.pop() {
                if std::mem::replace(&mut visited[x], true) {
                    continue;
                }
                let mut distinct_preds = preds[x].clone();
                distinct_preds.sort_unstable();
                distinct_preds.dedup();
                if distinct_preds.len() > 1 {
                    let V::Inst(j) = self.phi(x, ty) else {
                        unreachable!()
                    };
                    join[x] = Some(j);
                    joins.push(x);
                }
                work.extend(
                    distinct_preds
                        .into_iter()
                        .filter(|p| !copy_at.contains_key(p)),
                );
            }

            let copied = |k: usize| copies[k].1.get(&v).copied().unwrap_or(undef);
            let value_at_start = |mut x: usize| loop {
                if let Some(j) = join[x] {
                    return V::Inst(j);
                }
                let Some(&p) = preds[x].first() else {
                    return undef;
                };
                if let Some(&k) = copy_at.get(&p) {
                    return copied(k);
                }
                x = p;
            };
            let value_at_end = |p: usize| match copy_at.get(&p) {
                Some(&k) => copied(k),
                None => value_at_start(p),
            };

            for &x in &joins {
                let incoming = preds[x].iter().map(|&p| (value_at_end(p), p)).collect();
                self.insts[join[x].unwrap() as usize].op = Op::Phi(incoming);
            }

            // Iterative trivial-phi removal.
            let mut same: FxHashMap<u32, V> = FxHashMap::default();
            let resolve_same = |same: &FxHashMap<u32, V>, mut w: V| {
                while let V::Inst(i) = w
                    && let Some(&r) = same.get(&i)
                {
                    w = r;
                }
                w
            };
            let mut changed = true;
            while changed {
                changed = false;
                for &x in &joins {
                    let j = join[x].unwrap();
                    if same.contains_key(&j) {
                        continue;
                    }
                    let Op::Phi(incoming) = &self.insts[j as usize].op else {
                        continue;
                    };
                    let (mut unique, mut multiple) = (None, false);
                    for &(w, _) in incoming {
                        let w = resolve_same(&same, w);
                        if w == V::Inst(j) || unique == Some(w) {
                            continue;
                        }
                        if unique.is_some() {
                            multiple = true;
                            break;
                        }
                        unique = Some(w);
                    }
                    if !multiple {
                        same.insert(j, unique.unwrap_or(undef));
                        changed = true;
                    }
                }
            }

            for &x in &joins {
                let j = join[x].unwrap();
                if same.contains_key(&j) {
                    self.blocks[x].phis.retain(|&p| p != j);
                } else if let Op::Phi(incoming) = &mut self.insts[j as usize].op {
                    incoming
                        .iter_mut()
                        .for_each(|e| e.0 = resolve_same(&same, e.0));
                }
            }

            for (u, at) in uses {
                match at {
                    UseSite::Join(p, k) => {
                        let from = match &self.insts[p as usize].op {
                            Op::Phi(incoming) => incoming[k].1,
                            _ => continue,
                        };
                        let w = resolve_same(&same, value_at_end(from));
                        if let Op::Phi(incoming) = &mut self.insts[p as usize].op {
                            incoming[k].0 = w;
                        }
                    }
                    UseSite::Body(i) => {
                        let w = resolve_same(&same, value_at_start(u));
                        map_operands(&mut self.insts[i as usize].op, |x| {
                            if *x == V::Inst(v) {
                                *x = w;
                            }
                        });
                    }
                    UseSite::Branch => {
                        if let Some(Term::CondBr(c, t, f)) = self.blocks[u].term
                            && c == V::Inst(v)
                        {
                            let w = resolve_same(&same, value_at_start(u));
                            self.blocks[u].term = Some(Term::CondBr(w, t, f));
                        }
                    }
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::emit::bitcode::{Bin, pred};

    fn test_module(n: usize) -> (Module, Vec<usize>) {
        let mut m = Module::default();
        let void = m.void();
        let main_ty = m.func_ty(void, vec![]);
        let _ = m.ptr(main_ty);
        m.function("main", main_ty, None, true);
        let blocks = (0..n).map(|_| m.new_block()).collect();
        (m, blocks)
    }

    /// Verifies strict SSA invariants across all reachable blocks and emits bitcode.
    fn assert_valid_ssa(m: &Module) {
        let (rpo, preds, idom) = m.analyze();
        let dominates = |a: usize, mut b: usize| loop {
            if a == b {
                return true;
            }
            if b == 0 || idom[b] == usize::MAX {
                return false;
            }
            b = idom[b];
        };

        let mut def_block = vec![usize::MAX; m.insts.len()];
        let mut def_pos = vec![usize::MAX; m.insts.len()];
        for &b in &rpo {
            for (k, &i) in m.blocks[b].phis.iter().enumerate() {
                def_block[i as usize] = b;
                def_pos[i as usize] = k;
            }
            let base = m.blocks[b].phis.len();
            for (k, &i) in m.blocks[b].body.iter().enumerate() {
                def_block[i as usize] = b;
                def_pos[i as usize] = base + k;
            }
        }

        let check_dom = |v: V, user_b: usize, user_pos: usize| {
            if let V::Inst(i) = v {
                let db = def_block[i as usize];
                assert_ne!(db, usize::MAX, "use of undefined instruction {i} in block {user_b}");
                if db == user_b {
                    assert!(
                        def_pos[i as usize] < user_pos,
                        "instruction {i} used before definition in block {user_b}"
                    );
                } else {
                    assert!(
                        dominates(db, user_b),
                        "def block {db} of inst {i} does not dominate use in block {user_b}"
                    );
                }
            }
        };

        for &b in &rpo {
            let mut uniq_preds = preds[b].clone();
            uniq_preds.sort_unstable();
            uniq_preds.dedup();
            for &p in &m.blocks[b].phis {
                let Op::Phi(incoming) = &m.insts[p as usize].op else {
                    panic!("non-phi in phis list");
                };
                for &pred_blk in &uniq_preds {
                    let count = incoming.iter().filter(|x| x.1 == pred_blk).count();
                    assert!(
                        count >= 1,
                        "phi {p} in block {b} missing incoming edge for pred {pred_blk}"
                    );
                }
                for &(v, from) in incoming {
                    assert!(
                        preds[b].contains(&from),
                        "phi {p} in block {b} has stale incoming pred {from}"
                    );
                    if let V::Inst(i) = v {
                        let db = def_block[i as usize];
                        assert_ne!(db, usize::MAX, "phi {p} reads undefined inst {i}");
                        assert!(
                            dominates(db, from),
                            "phi {p} edge {from}->{b}: def block {db} does not dominate {from}"
                        );
                    }
                }
            }
            let base = m.blocks[b].phis.len();
            for (k, &i) in m.blocks[b].body.iter().enumerate() {
                for_each_operand(&m.insts[i as usize].op, |v| {
                    check_dom(v, b, base + k);
                });
            }
            if let Some(Term::CondBr(c, ..)) = m.blocks[b].term {
                check_dom(c, b, base + m.blocks[b].body.len());
            }
        }
        let bytes = m.write();
        assert!(!bytes.is_empty());
    }

    #[test]
    fn side_entered_tail_in_loop_is_copied() {
        let (mut m, b) = test_module(8);
        let (entry, h, a, bb, s, t, latch, exit) =
            (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7]);
        let i32t = m.int(32);
        let (z, one, two, three) = (m.i32(0), m.i32(1), m.i32(2), m.i32(3));
        let mut pad = one;
        for _ in 0..32 {
            pad = m.bin(entry, Bin::Add, pad, one);
        }
        m.terminate(entry, Term::Br(h));
        let iv = m.phi(h, i32t);
        let c1 = m.cmp(h, pred::EQ, iv, z);
        m.terminate(h, Term::CondBr(c1, a, bb));
        let va = m.bin(a, Bin::Add, iv, one);
        m.terminate(a, Term::Br(s));
        let c2 = m.cmp(bb, pred::EQ, iv, two);
        m.terminate(bb, Term::CondBr(c2, s, t));
        let ps = m.phi(s, i32t);
        m.set_phi(ps, vec![(va, a), (three, bb)]);
        let sv = m.bin(s, Bin::Add, ps, pad);
        m.terminate(s, Term::Br(t));
        let pt = m.phi(t, i32t);
        m.set_phi(pt, vec![(sv, s), (two, bb)]);
        let next = m.bin(t, Bin::Add, pt, one);
        let done = m.cmp(t, pred::EQ, next, three);
        m.terminate(t, Term::CondBr(done, exit, latch));
        m.terminate(latch, Term::Br(h));
        m.set_phi(iv, vec![(z, entry), (next, latch)]);
        m.terminate(exit, Term::Ret);

        assert!(m.duplicate_loop_tails() >= 1);
        assert!(!m.reached()[s]);
        assert!(matches!(m.term(s), Some(Term::Ret)));
        assert_valid_ssa(&m);
    }

    #[test]
    fn side_entered_tail_outside_loop_stays() {
        let (mut m, b) = test_module(6);
        let (entry, a, bb, s, t, exit) = (b[0], b[1], b[2], b[3], b[4], b[5]);
        let i32t = m.int(32);
        let (z, one, two) = (m.i32(0), m.i32(1), m.i32(2));
        let c1 = m.cmp(entry, pred::EQ, z, one);
        m.terminate(entry, Term::CondBr(c1, a, bb));
        m.terminate(a, Term::Br(s));
        let c2 = m.cmp(bb, pred::EQ, z, two);
        m.terminate(bb, Term::CondBr(c2, s, t));
        let ps = m.phi(s, i32t);
        m.set_phi(ps, vec![(one, a), (two, bb)]);
        let _ = m.bin(s, Bin::Add, ps, one);
        m.terminate(s, Term::Br(t));
        m.terminate(t, Term::Br(exit));
        m.terminate(exit, Term::Ret);

        assert_eq!(m.duplicate_loop_tails(), 0);
        assert!(m.reached()[s]);
    }

    #[test]
    fn read_below_reconstructs_ssa_with_braun_phis() {
        // Loop: entry -> h -> (a | bb)
        //   a -> s
        //   bb -> c2 ? s : t
        //   s (side-entered tail, defines `sv` & `cond`):
        //      cond ? m1 : m2
        //   m1 -> join_s, m2 -> join_s
        //   join_s: reads `sv` directly in body (`res = sv + one`) -> t
        //   t: phi(res from join_s, two from bb) -> done ? exit : latch -> h
        // Duplicating `s` into `a` and a new block `nb` (from `bb`) forces
        // Braun phi placement at `m1`, `m2`, and `join_s` for `sv`!
        let (mut m, b) = test_module(11);
        let (entry, h, a, bb, s, m1, m2, join_s, t, latch, exit) =
            (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10]);
        let i32t = m.int(32);
        let (z, one, two, three) = (m.i32(0), m.i32(1), m.i32(2), m.i32(3));
        let mut pad = one;
        for _ in 0..160 {
            pad = m.bin(entry, Bin::Add, pad, one);
        }
        m.terminate(entry, Term::Br(h));
        let iv = m.phi(h, i32t);
        let c1 = m.cmp(h, pred::EQ, iv, z);
        m.terminate(h, Term::CondBr(c1, a, bb));
        let va = m.bin(a, Bin::Add, iv, one);
        m.terminate(a, Term::Br(s));
        let c2 = m.cmp(bb, pred::EQ, iv, two);
        m.terminate(bb, Term::CondBr(c2, s, t));
        let ps = m.phi(s, i32t);
        m.set_phi(ps, vec![(va, a), (three, bb)]);
        let sv = m.bin(s, Bin::Add, ps, pad);
        let cs = m.cmp(s, pred::EQ, sv, two);
        m.terminate(s, Term::CondBr(cs, m1, m2));
        m.terminate(m1, Term::Br(join_s));
        m.terminate(m2, Term::Br(join_s));
        let res = m.bin(join_s, Bin::Add, sv, one);
        let rlf_ty = m.func_ty(i32t, vec![i32t, i32t]);
        m.ptr(rlf_ty);
        let f_rlf = m.function(
            "dx.op.waveReadLaneFirst.i32",
            rlf_ty,
            Some(Attr::NoUnwind),
            false,
        );
        let op118 = m.i32(118);
        let res_u = m.call(join_s, f_rlf, vec![op118, res]);
        m.terminate(join_s, Term::Br(t));
        let pt = m.phi(t, i32t);
        m.set_phi(pt, vec![(res_u, join_s), (two, bb)]);
        let next = m.bin(t, Bin::Add, pt, one);
        let done = m.cmp(t, pred::EQ, next, three);
        m.terminate(t, Term::CondBr(done, exit, latch));
        m.terminate(latch, Term::Br(h));
        m.set_phi(iv, vec![(z, entry), (next, latch)]);
        m.terminate(exit, Term::Ret);

        let copied = m.duplicate_loop_tails();
        assert!(copied >= 1);
        assert!(!m.reached()[s]);
        assert!(matches!(m.term(s), Some(Term::Ret)));
        assert!(!m.blocks[join_s].phis.is_empty());
        assert_valid_ssa(&m);
    }

    fn make_loop_with_tail_op(build_op: impl FnOnce(&mut Module, usize) -> V) -> Module {
        let (mut m, b) = test_module(8);
        let (entry, h, a, bb, s, t, latch, exit) =
            (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7]);
        let i32t = m.int(32);
        let (z, one, two, three) = (m.i32(0), m.i32(1), m.i32(2), m.i32(3));
        let mut pad = one;
        for _ in 0..160 {
            pad = m.bin(entry, Bin::Add, pad, one);
        }
        m.terminate(entry, Term::Br(h));
        let iv = m.phi(h, i32t);
        let c1 = m.cmp(h, pred::EQ, iv, z);
        m.terminate(h, Term::CondBr(c1, a, bb));
        let va = m.bin(a, Bin::Add, iv, one);
        m.terminate(a, Term::Br(s));
        let c2 = m.cmp(bb, pred::EQ, iv, two);
        m.terminate(bb, Term::CondBr(c2, s, t));
        let ps = m.phi(s, i32t);
        m.set_phi(ps, vec![(va, a), (three, bb)]);
        let special = build_op(&mut m, s);
        let sv = m.bin(s, Bin::Add, ps, special);
        let sv = m.bin(s, Bin::Add, sv, pad);
        m.terminate(s, Term::Br(t));
        let pt = m.phi(t, i32t);
        m.set_phi(pt, vec![(sv, s), (two, bb)]);
        let next = m.bin(t, Bin::Add, pt, one);
        let done = m.cmp(t, pred::EQ, next, three);
        m.terminate(t, Term::CondBr(done, exit, latch));
        m.terminate(latch, Term::Br(h));
        m.set_phi(iv, vec![(z, entry), (next, latch)]);
        m.terminate(exit, Term::Ret);
        m
    }

    #[test]
    fn non_duplicable_ops_prevent_copy() {
        let mut m_wave = make_loop_with_tail_op(|m, s| {
            let i32t = m.int(32);
            let fty = m.func_ty(i32t, vec![i32t, i32t]);
            m.ptr(fty);
            let f = m.function(
                "dx.op.waveReadLaneFirst.i32",
                fty,
                Some(Attr::NoUnwind),
                false,
            );
            let op = m.i32(118);
            let one = m.i32(1);
            m.call(s, f, vec![op, one])
        });
        assert_eq!(m_wave.duplicate_loop_tails(), 0);

        let mut m_bar = make_loop_with_tail_op(|m, s| {
            let i32t = m.int(32);
            let void = m.void();
            let fty = m.func_ty(void, vec![i32t, i32t]);
            m.ptr(fty);
            let f = m.function("dx.op.barrier", fty, Some(Attr::NoDuplicate), false);
            let op = m.i32(80);
            let mode = m.i32(9);
            m.call(s, f, vec![op, mode]);
            m.i32(1)
        });
        assert_eq!(m_bar.duplicate_loop_tails(), 0);

        let mut m_smp = make_loop_with_tail_op(|m, s| {
            let i32t = m.int(32);
            let fty = m.func_ty(i32t, vec![i32t, i32t]);
            m.ptr(fty);
            let f = m.function("dx.op.sample.f32", fty, Some(Attr::ReadOnly), false);
            let op = m.i32(60);
            let zero = m.i32(0);
            m.call(s, f, vec![op, zero])
        });
        assert_eq!(m_smp.duplicate_loop_tails(), 0);

        let mut m_rq = make_loop_with_tail_op(|m, s| {
            let i32t = m.int(32);
            let fty = m.func_ty(i32t, vec![i32t, i32t]);
            m.ptr(fty);
            let f = m.function("dx.op.allocateRayQuery", fty, Some(Attr::NoUnwind), false);
            let op = m.i32(178);
            let flags = m.i32(0);
            m.call(s, f, vec![op, flags])
        });
        assert_eq!(m_rq.duplicate_loop_tails(), 0);
    }

    #[test]
    fn non_joinable_handle_escape_prevents_copy() {
        let (mut m, b) = test_module(8);
        let (entry, h, a, bb, s, t, latch, exit) =
            (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7]);
        let i32t = m.int(32);
        let i8t = m.int(8);
        let ptr_i8 = m.ptr(i8t);
        let handle_ty = m.named_struct("dx.types.Handle", vec![ptr_i8]);
        let f_ty = m.func_ty(handle_ty, vec![i32t, i32t]);
        m.ptr(f_ty);
        let f_handle = m.function("dx.op.createHandleFromHeap", f_ty, Some(Attr::ReadNone), false);
        let u_ty = m.func_ty(i32t, vec![i32t, handle_ty]);
        m.ptr(u_ty);
        let f_use = m.function("dx.op.useHandle", u_ty, Some(Attr::NoUnwind), false);

        let (z, one, two, three) = (m.i32(0), m.i32(1), m.i32(2), m.i32(3));
        let op218 = m.i32(218);
        let op0 = m.i32(0);
        let mut pad = one;
        for _ in 0..48 {
            pad = m.bin(entry, Bin::Add, pad, one);
        }
        let _ = pad;
        m.terminate(entry, Term::Br(h));
        let iv = m.phi(h, i32t);
        let c1 = m.cmp(h, pred::EQ, iv, z);
        m.terminate(h, Term::CondBr(c1, a, bb));
        let va = m.bin(a, Bin::Add, iv, one);
        m.terminate(a, Term::Br(s));
        let c2 = m.cmp(bb, pred::EQ, iv, two);
        m.terminate(bb, Term::CondBr(c2, s, t));
        let ps = m.phi(s, i32t);
        m.set_phi(ps, vec![(va, a), (three, bb)]);
        let h_val = m.call(s, f_handle, vec![op218, ps]);
        let cs = m.cmp(s, pred::EQ, ps, one);
        let m1 = m.new_block();
        let m2 = m.new_block();
        let join_s = m.new_block();
        m.terminate(s, Term::CondBr(cs, m1, m2));
        m.terminate(m1, Term::Br(join_s));
        m.terminate(m2, Term::Br(join_s));
        let h_used = m.call(join_s, f_use, vec![op0, h_val]);
        m.terminate(join_s, Term::Br(t));
        let pt = m.phi(t, i32t);
        m.set_phi(pt, vec![(h_used, join_s), (two, bb)]);
        let next = m.bin(t, Bin::Add, pt, one);
        let done = m.cmp(t, pred::EQ, next, three);
        m.terminate(t, Term::CondBr(done, exit, latch));
        m.terminate(latch, Term::Br(h));
        m.set_phi(iv, vec![(z, entry), (next, latch)]);
        m.terminate(exit, Term::Ret);

        assert_eq!(m.duplicate_loop_tails(), 0);
        assert!(m.reached()[s]);
    }

    #[test]
    fn folded_latch_tail_is_preserved() {
        let (mut m, b) = test_module(9);
        let (entry, h, disp, a, bb, s, latch_s, latch_b, exit) =
            (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8]);
        let i32t = m.int(32);
        let (z, one, two, three) = (m.i32(0), m.i32(1), m.i32(2), m.i32(3));
        let mut pad = one;
        for _ in 0..160 {
            pad = m.bin(entry, Bin::Add, pad, one);
        }
        m.terminate(entry, Term::Br(h));
        let iv = m.phi(h, i32t);
        let done = m.cmp(h, pred::EQ, iv, three);
        m.terminate(h, Term::CondBr(done, exit, disp));
        let c1 = m.cmp(disp, pred::EQ, iv, z);
        m.terminate(disp, Term::CondBr(c1, a, bb));
        let va = m.bin(a, Bin::Add, iv, one);
        m.terminate(a, Term::Br(s));
        let c2 = m.cmp(bb, pred::EQ, iv, two);
        m.terminate(bb, Term::CondBr(c2, s, latch_b));
        let ps = m.phi(s, i32t);
        m.set_phi(ps, vec![(va, a), (three, bb)]);
        let sv = m.bin(s, Bin::Add, ps, pad);
        m.terminate(s, Term::Br(latch_s));
        m.terminate(latch_s, Term::Br(h));
        m.terminate(latch_b, Term::Br(h));
        m.set_phi(iv, vec![(z, entry), (sv, latch_s), (two, latch_b)]);
        m.terminate(exit, Term::Ret);

        assert_eq!(m.duplicate_loop_tails(), 0);
        assert!(m.reached()[s]);
    }

    #[test]
    fn budget_overflow_rolls_back_all_copies_and_consts() {
        let (mut m, b) = test_module(15);
        let (entry, h, a1, b1, s1, m1a, m1b, j1, a2, b2, s2, t, latch, exit, _unused) = (
            b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12],
            b[13], b[14],
        );
        let i32t = m.int(32);
        let (z, one, two, three) = (m.i32(0), m.i32(1), m.i32(2), m.i32(3));
        let mut pad = one;
        for _ in 0..40 {
            pad = m.bin(entry, Bin::Add, pad, one);
        }
        m.terminate(entry, Term::Br(h));
        let iv = m.phi(h, i32t);
        let c1 = m.cmp(h, pred::EQ, iv, z);
        m.terminate(h, Term::CondBr(c1, a1, b1));
        m.terminate(a1, Term::Br(s1));
        let c2 = m.cmp(b1, pred::EQ, iv, one);
        m.terminate(b1, Term::CondBr(c2, s1, j1));
        let ps1 = m.phi(s1, i32t);
        m.set_phi(ps1, vec![(one, a1), (two, b1)]);
        let sv1 = m.bin(s1, Bin::Add, ps1, pad);
        let cs1 = m.cmp(s1, pred::EQ, sv1, two);
        m.terminate(s1, Term::CondBr(cs1, m1a, m1b));
        m.terminate(m1a, Term::Br(j1));
        m.terminate(m1b, Term::Br(j1));
        let _r1 = m.bin(j1, Bin::Add, sv1, one);
        let c3 = m.cmp(j1, pred::EQ, iv, two);
        m.terminate(j1, Term::CondBr(c3, a2, b2));
        m.terminate(a2, Term::Br(s2));
        let c4 = m.cmp(b2, pred::EQ, iv, three);
        m.terminate(b2, Term::CondBr(c4, s2, t));
        let ps2 = m.phi(s2, i32t);
        m.set_phi(ps2, vec![(one, a2), (two, b2)]);
        let mut big = ps2;
        for _ in 0..24 {
            big = m.bin(s2, Bin::Add, big, one);
        }
        m.terminate(s2, Term::Br(t));
        let pt = m.phi(t, i32t);
        m.set_phi(pt, vec![(big, s2), (two, b2)]);
        let next = m.bin(t, Bin::Add, pt, one);
        let done = m.cmp(t, pred::EQ, next, three);
        m.terminate(t, Term::CondBr(done, exit, latch));
        m.terminate(latch, Term::Br(h));
        m.set_phi(iv, vec![(z, entry), (next, latch)]);
        m.terminate(exit, Term::Ret);

        let before_insts = m.insts.len();
        let before_blocks = m.blocks.len();
        let before_consts = m.consts.len();
        let before_const_ids = m.const_ids.len();

        assert_eq!(m.duplicate_loop_tails(), 0);
        assert_eq!(m.insts.len(), before_insts);
        assert_eq!(m.blocks.len(), before_blocks);
        assert_eq!(m.consts.len(), before_consts);
        assert_eq!(m.const_ids.len(), before_const_ids);
        assert!(m.reached()[s1]);
        assert!(m.reached()[s2]);
    }

    #[test]
    fn dead_block_condbr_does_not_keep_phis_alive() {
        let (mut m, b) = test_module(10);
        let (entry, h, a, bb, s, u1, u2, t, latch, exit) =
            (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9]);
        let i32t = m.int(32);
        let (z, one, two, three) = (m.i32(0), m.i32(1), m.i32(2), m.i32(3));
        let mut pad = one;
        for _ in 0..160 {
            pad = m.bin(entry, Bin::Add, pad, one);
        }
        m.terminate(entry, Term::Br(h));
        let iv = m.phi(h, i32t);
        let c1 = m.cmp(h, pred::EQ, iv, z);
        m.terminate(h, Term::CondBr(c1, a, bb));
        let va = m.bin(a, Bin::Add, iv, one);
        m.terminate(a, Term::Br(s));
        let c2 = m.cmp(bb, pred::EQ, iv, two);
        m.terminate(bb, Term::CondBr(c2, s, t));
        let ps = m.phi(s, i32t);
        m.set_phi(ps, vec![(va, a), (three, bb)]);
        let sv = m.bin(s, Bin::Add, ps, pad);
        let orig_cond = m.cmp(s, pred::EQ, sv, two);
        m.terminate(s, Term::CondBr(orig_cond, u1, u2));
        m.terminate(u1, Term::Br(t));
        m.terminate(u2, Term::Br(t));
        let pt = m.phi(t, i32t);
        m.set_phi(pt, vec![(sv, u1), (sv, u2), (two, bb)]);
        let next = m.bin(t, Bin::Add, pt, one);
        let done = m.cmp(t, pred::EQ, next, three);
        m.terminate(t, Term::CondBr(done, exit, latch));
        m.terminate(latch, Term::Br(h));
        m.set_phi(iv, vec![(z, entry), (next, latch)]);
        m.terminate(exit, Term::Ret);

        let V::Inst(orig_cond_idx) = orig_cond else {
            unreachable!()
        };
        assert!(m.duplicate_loop_tails() >= 1);
        assert!(!m.reached()[s]);
        assert!(matches!(m.term(s), Some(Term::Ret)));
        let live = m.live();
        assert!(
            !live[orig_cond_idx as usize],
            "stale CondBr on dead block kept original condition alive"
        );
        assert_valid_ssa(&m);
    }

    #[test]
    fn irreducible_cfg_bails_out_safely() {
        let (mut m, b) = test_module(5);
        let (entry, l1, l2, exit, unused) = (b[0], b[1], b[2], b[3], b[4]);
        let _ = unused;
        let (z, one) = (m.i32(0), m.i32(1));
        let c0 = m.cmp(entry, pred::EQ, z, one);
        m.terminate(entry, Term::CondBr(c0, l1, l2));
        m.terminate(l1, Term::Br(l2));
        let c1 = m.cmp(l2, pred::EQ, z, z);
        m.terminate(l2, Term::CondBr(c1, exit, l1));
        m.terminate(exit, Term::Ret);

        assert_eq!(m.duplicate_loop_tails(), 0);
    }
}
