# Performance Budgets

Fusion treats every main-thread path as code that runs inside a frame, many times, on the slowest supported device. `PERFORMANCE.md` sets three budgets per call: 5 µs per frame, 50 µs per value change, and 1 ms per appearance. Work that is slower than those budgets moves off the main thread. Each hot path has a benchmark in the test suite, and each change is judged by before and after numbers from the same machine.

```text
Where the code runs             Budget (Release, per call)
------------------------------  ---------------------------------------
every frame                     <= 5 us, no avoidable allocation
  (tick, draw, animating body)
once per value change           <= 50 us
  (parse, prepare, cache lookup)
once per appearance             <= 1 ms
  (view model, first layout)
anything slower                 off the main thread
  (disk, network, JSON, decode,
   hashing, large formatting)
```

A budget is a ceiling, not a target. If the work can be made much cheaper with reasonable code, make it cheaper.

## Frame arithmetic

At 120 Hz, a frame has 8.3 ms for everything: the app's own work, layout, SwiftUI diffing, and drawing. Fusion is a dependency, so it gets a small slice of that, shared by every label, cell, and animation on screen at once. The 5 µs per-frame budget is the ceiling for each call in that slice.

## How the budgets are enforced

- Every hot path has a `measureLoop` benchmark in a `*PerformanceTests` suite under `Fusion/Tests/`.
- A new benchmark gets a `CATALOG` entry in `Benchmarks/Report/js/10-data.js`, so it appears in the HTML report.
- Each optimization records before and after numbers from the same machine and configuration.
- Regression gates: instructions retired rising by more than 10% fails the check (the primary gate, stable across runs), and wall time rising by more than 25% fails it (the secondary gate).
- If the standard approach misses the budget, a better technique is used, such as precomputed segments, lookup tables, render-time renderers, Accelerate, Core Text, or Metal. The reason is recorded with numbers.

## Published numbers

The README publishes this subset from the committed baseline on Apple M4 Pro, Release:

| Hot path | Cost |
| --- | --- |
| `ThreadSafe` read / mutate | 6–7 ns |
| Silent logger call | 5 ns |
| Image memory-cache hit | about 100 ns |
| Idle `flushPendingWrites()` | about 134 ns |
| `InMemoryCache.getOrSet` | about 74 ns |
| Number to localized string | about 670 ns |
| File storage write | about 3 µs |
| Present-key cold read from disk | about 17 µs |
| Downsampled 1024 to 128 image decode | about 2.8 ms, about one third the peak memory of a full decode |

## Baseline values used in these articles

The baseline file `Benchmarks/Baselines/2.1.1-M4Pro.md` records Time/op in nanoseconds. The values below are the ones quoted in these articles.

| Benchmark | macOS (ns) | iOS (ns) |
| --- | ---: | ---: |
| `testThreadSafeRead` | 6 | 6 |
| `testThreadSafeMutate` | 7 | 6 |
| `testSilentLoggerWithoutSaving` | 5 | 6 |
| `testInMemoryCacheGetOrSet` | 74 | 73 |
| `testFlushPendingWritesWhenIdle` | 134 | 197 |
| `testFlushPendingWritesWith50TrackedFileKeys` | 11,494,000 | 16,405,000 |
| `testFileStorageWrites` | 3,249 | 3,412 |
| `testPresentKeyColdReads` | 16,692 | 38,495 |
| `testAbsentKeyReads` | 2,945 | 8,592 |
| `testStateStorageSetAndRead` | 2,872 | 2,820 |
| `testKeychainWriteAndRead` | 10,150,276 | 2,310,004 |
| `testSendToTenSubscribers` | 3,256 | 3,408 |
| `testEaseCalculate` | 6 | 8 |
| `testNumberToString` | 672 | 622 |
| `testAppGroupURL` | 45 | 41 |

The iOS image benchmarks in the same file are these: `testMemoryCacheHit` 104 ns, `testMemoryCacheMiss` 142 ns, `testURLCacheAppGroupAccess` 1,148 ns, `testDecodeFullSize1024` 1,422,260 ns with 121,621 kB peak memory, `testDecodeDownsampled1024To128` 2,794,540 ns with 40,396 kB peak memory, and `testFlushCacheWith20Images` 22,800 ns.

The baseline header records the commit and a dirty working tree (`dirty: yes`), so compare new runs against it with the same machine and configuration.

## Reading a benchmark

- Time/op is the number that the budgets apply to. The CPU time, instruction, cycle, and memory columns explain why a number changed.
- The Ops column is the operation count that each measurement is divided by, as the baseline header states.
- The Time RSD column shows the spread. A row with a large RSD, such as `testURLCacheLoadAndDecode` at 58.347%, is a rough figure.

## Complexity and cost

This article defines no runtime code. The cost of each path is the Time/op of its benchmark, listed above, and the Big-O of each path is documented in the article that owns it.

## Common mistakes

- Judging a hot path by a single run. Compare the same benchmark across runs with the same machine and configuration.
- Measuring in Debug. Budgets apply to Release numbers.
- Adding main-thread work to a frame callback and calling it fine because the average looks small. Budgets apply to the slowest device.
- Optimizing a path without a benchmark, so the change has no before and after numbers.
- Treating the README numbers as a guarantee for a different device. They come from one Apple M4 Pro machine.
- Forgetting the `CATALOG` entry, so the new benchmark does not appear in the HTML report.

## See also

- <doc:CheatSheet>
- <doc:AnimationWithTween>
- <doc:TextAnimations>
- <doc:ImagePipeline>
- <doc:ThrottlingAndPersistence>
- `DataBindable.bind(key:cancellable:callback:)`
- ``Tween``
