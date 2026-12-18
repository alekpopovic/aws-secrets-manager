# Cache benchmark results

Run `bundle exec ruby -Ilib benchmark/scale.rb` on the same machine for each revision. The script fills the cache with 128-byte strings, performs 500 individual hits per size and measures wall-clock latency with a monotonic clock. It reports the live heap delta after GC and allocations during the sample. This is an in-process microbenchmark on Ruby 4.0.10. No AWS calls are involved.

| Entries | Initial p50 µs | Revised p50 µs | Revised p95 µs | Revised p99 µs | Allocations | Heap delta bytes |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 10 | 10.39 | 21.13 | 30.17 | 40.77 | 7,563 | 3,568 |
| 100 | 19.17 | 12.78 | 15.75 | 22.59 | 7,508 | 31,424 |
| 1,000 | 70.74 | 12.95 | 22.29 | 31.84 | 7,504 | 308,768 |
| 10,000 | 717.31 | 12.26 | 18.93 | 24.86 | 7,504 | 3,258,848 |

The baseline was measured before the cache storage refactor using the script introduced in 09113f0. The revised run includes the optional cache features. Larger warm caches benefit from skipping full expiry scans until an entry is due. The ten-entry sample was slower. At 10,000 entries the original heap delta was 2,858,848 bytes. Explicit expiry and byte accounting add metadata. Timing varies with CPU load, GC and Ruby version. Repeat before sizing production workers.
