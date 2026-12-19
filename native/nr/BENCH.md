# vodka_nr on the RX 7900 XTX

`nr_bench.exe`, outside the game: the whole of `vnr_record` in GPU time, network and processing. RX 7900 XTX
(gfx1100), driver 32.0.32029.2010, Windows 11, DLSSNR-AMD `9419050`, network `CC_SMALL_FP8` (310.9.16), measured on
2026-12-18. Three rounds of every case, interleaved, one at a time with nothing else running; 1200 frames each (600 at
4K) after 120 to warm up. The picture is a still test pattern, so this is cost, not quality.

| Output | Reused frames | Network size | Mean, ms (3 rounds) | Median, ms | 99th percentile, ms | Card memory |
| --- | ---: | ---: | --- | --- | --- | ---: |
| 1920x1080 | off | 100% | 9.29 / 9.37 / 9.40 | 9.29 / 9.37 / 9.39 | 9.61 / 9.57 / 9.61 | 826 MB |
| 1920x1080 | 1 | 100% | 5.70 / 5.74 / 5.76 | 10.07 / 10.17 / 10.22 | 10.64 / 10.64 / 10.67 | 1461 MB |
| 1920x1080 | 3 | 100% | 3.32 / 3.33 / 3.34 | 1.07 / 1.08 / 1.09 | 10.33 / 10.28 / 10.30 | 1461 MB |
| 1920x1080 | off | 75% | 5.56 / 5.60 / 5.60 | 5.55 / 5.59 / 5.60 | 5.87 / 5.67 / 5.69 | 649 MB |
| 1920x1080 | off | 50% | 3.25 / 3.25 / 3.25 | 3.23 / 3.25 / 3.25 | 3.65 / 3.29 / 3.29 | 489 MB |
| 2560x1440 | off | 100% | 15.20 / 15.25 / 15.28 | 15.17 / 15.22 / 15.26 | 15.66 / 15.58 / 15.59 | 1202 MB |
| 3840x2160 | off | 100% | 34.43 / 34.53 / 34.53 | 34.42 / 34.51 / 34.53 | 34.93 / 34.98 / 35.00 | 2216 MB |

- **Frame reuse trades card memory for time.** One reused frame takes 635 MB more and 39% off the mean; three take the
  same memory and 64% off. The frames are uneven: the network's own take about 10 ms, the rebuilt ones about 1 ms.
- **A smaller network does as much without that.** At 75% every frame takes 5.6 ms, and it needs less memory.

Raw lines:

```json
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":1920,"h":1080,"reuse":0,"scale":1.00,"median_ms":9.285,"p99_ms":9.612,"mean_ms":9.295,"vram_mb":826,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":1920,"h":1080,"reuse":1,"scale":1.00,"median_ms":10.071,"p99_ms":10.639,"mean_ms":5.704,"vram_mb":1461,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":1920,"h":1080,"reuse":3,"scale":1.00,"median_ms":1.075,"p99_ms":10.326,"mean_ms":3.316,"vram_mb":1461,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":1920,"h":1080,"reuse":0,"scale":0.75,"median_ms":5.553,"p99_ms":5.870,"mean_ms":5.563,"vram_mb":649,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":1920,"h":1080,"reuse":0,"scale":0.50,"median_ms":3.232,"p99_ms":3.653,"mean_ms":3.245,"vram_mb":489,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":2560,"h":1440,"reuse":0,"scale":1.00,"median_ms":15.167,"p99_ms":15.664,"mean_ms":15.196,"vram_mb":1202,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":3840,"h":2160,"reuse":0,"scale":1.00,"median_ms":34.417,"p99_ms":34.929,"mean_ms":34.433,"vram_mb":2216,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":1920,"h":1080,"reuse":0,"scale":1.00,"median_ms":9.368,"p99_ms":9.568,"mean_ms":9.373,"vram_mb":826,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":1920,"h":1080,"reuse":1,"scale":1.00,"median_ms":10.166,"p99_ms":10.637,"mean_ms":5.743,"vram_mb":1461,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":1920,"h":1080,"reuse":3,"scale":1.00,"median_ms":1.082,"p99_ms":10.283,"mean_ms":3.332,"vram_mb":1461,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":1920,"h":1080,"reuse":0,"scale":0.75,"median_ms":5.595,"p99_ms":5.670,"mean_ms":5.596,"vram_mb":649,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":1920,"h":1080,"reuse":0,"scale":0.50,"median_ms":3.252,"p99_ms":3.289,"mean_ms":3.252,"vram_mb":489,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":2560,"h":1440,"reuse":0,"scale":1.00,"median_ms":15.222,"p99_ms":15.580,"mean_ms":15.252,"vram_mb":1202,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":3840,"h":2160,"reuse":0,"scale":1.00,"median_ms":34.514,"p99_ms":34.981,"mean_ms":34.526,"vram_mb":2216,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":1920,"h":1080,"reuse":0,"scale":1.00,"median_ms":9.393,"p99_ms":9.608,"mean_ms":9.398,"vram_mb":826,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":1920,"h":1080,"reuse":1,"scale":1.00,"median_ms":10.224,"p99_ms":10.667,"mean_ms":5.764,"vram_mb":1461,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":1920,"h":1080,"reuse":3,"scale":1.00,"median_ms":1.090,"p99_ms":10.302,"mean_ms":3.344,"vram_mb":1461,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":1920,"h":1080,"reuse":0,"scale":0.75,"median_ms":5.603,"p99_ms":5.688,"mean_ms":5.604,"vram_mb":649,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":1920,"h":1080,"reuse":0,"scale":0.50,"median_ms":3.255,"p99_ms":3.291,"mean_ms":3.255,"vram_mb":489,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":2560,"h":1440,"reuse":0,"scale":1.00,"median_ms":15.259,"p99_ms":15.588,"mean_ms":15.284,"vram_mb":1202,"changed":true}
{"gpu":"AMD Radeon RX 7900 XTX","network":"the ACO network, CC_SMALL_FP8 (caller), 71 dispatches, temporal","w":3840,"h":2160,"reuse":0,"scale":1.00,"median_ms":34.531,"p99_ms":34.997,"mean_ms":34.528,"vram_mb":2216,"changed":true}
```
