# Local testing artifacts — protobuf descriptor cache

Evidence captured while validating PR #398
(`perf/protobuf-descriptor-cache`). Not part of the shipped extension —
this directory exists on the
`perf/protobuf-descriptor-cache-local-testing` branch only.

## Layout

```
local-testing/
├── charts/      # PNG charts for PR comments / description
├── data/        # Raw inputs to the charts (CSV, gctrace, benchmark)
├── logs/        # k6 stdout from the end-to-end Kafka run
└── scripts/     # Load script, runner scripts, plot generator
```

## Headline results

| Metric (60 s, protobuf serialize+deserialize @ 500 iters/s) | BEFORE | AFTER | Delta |
|---|---:|---:|---:|
| Peak RSS, `GOGC=off`                       | 769 MiB | 167 MiB | **-78 %**  |
| GC cycles, default `GOGC`                  | 879     | 101     | **-89 %**  |
| `BenchmarkBuildProtobufRuntime` ns/op      | 52 219  | 542     | **-99 %**  |
| `BenchmarkBuildProtobufRuntime` allocs/op  | 605     | 10      | **-98 %**  |

BEFORE = `main` @ `d87e394`. AFTER = tip of `perf/protobuf-descriptor-cache`.

## Reproducing

1. Stand up a local Kafka + Schema Registry:
   ```sh
   docker run --rm -d --name fdd \
     -p 2181:2181 -p 3030:3030 -p 8081-8083:8081-8083 \
     -p 9581-9585:9581-9585 -p 9092:9092 \
     -e RUNTESTS=0 -e ADV_HOST=127.0.0.1 \
     lensesio/fast-data-dev:3.9.0
   ```
2. Build the two k6 binaries (requires `librdkafka`, `pkg-config`, `xk6`):
   ```sh
   CGO_ENABLED=1 xk6 build v1.7.1 \
     --with github.com/mostafa/xk6-kafka/v2=<path/to/main-checkout> \
     --output ./k6-before
   CGO_ENABLED=1 xk6 build v1.7.1 \
     --with github.com/mostafa/xk6-kafka/v2=<path/to/this-branch> \
     --output ./k6-after
   ```
3. Run the RSS samplers:
   ```sh
   scripts/run_with_rss_nogc.sh    ./k6-before scripts/protobuf_serialize_load.js before_nogc
   scripts/run_with_rss_nogc.sh    ./k6-after  scripts/protobuf_serialize_load.js after_nogc
   scripts/run_with_rss_gctrace.sh ./k6-before scripts/protobuf_serialize_load.js before_gc
   scripts/run_with_rss_gctrace.sh ./k6-after  scripts/protobuf_serialize_load.js after_gc
   ```
4. Regenerate charts (`pip install matplotlib`):
   ```sh
   python3 scripts/plot.py
   ```

## What each chart shows

- **`charts/bench_compare.png`** — `go test -bench` numbers, side by side.
  Strongest single piece of evidence: micro-level allocation cost drops
  ~99 % for the descriptor-build hot path.
- **`charts/rss_nogc.png`** — Process RSS over 60 s with `GOGC=off`.
  Removes GC reclamation so allocation pressure shows up directly as
  RSS. BEFORE peaks at 769 MiB; AFTER stays under 170 MiB.
- **`charts/rss_gc.png`** — Same workload with default GC. Both binaries
  hold steady at ~55 MiB (GC keeps pace) but BEFORE runs **879** GC
  cycles in 60 s vs AFTER's **101** — i.e. the cache removes ~8.7×
  the CPU spent in GC.
- **`charts/e2e_kafka_summary.png`** — A full k6 run of the existing
  `scripts/test_protobuf_with_schema_registry.js` script against a
  live Kafka + Schema Registry stack with the AFTER binary. All
  checks pass; full `kafka_reader_*` / `kafka_writer_*` metrics
  are produced as expected.

## Methodology notes

- RSS is sampled every 100 ms via `ps -o rss= -p <pid>` while the k6
  process runs. On macOS / BSD `ps` reports RSS in 1024-byte units;
  the runner script divides by 1024 to get MiB.
- `GOGC=off` was chosen for the headline chart because at default GC
  settings Go's runtime keeps RSS effectively flat even under heavy
  allocation churn — the cost manifests as GC cycle frequency, not
  resident memory. The `gctrace` variant of the runner captures
  exactly that.
- The load script (`scripts/protobuf_serialize_load.js`) deliberately
  performs no Kafka I/O — only `schemaRegistry.serialize()` /
  `.deserialize()` — so the measurement isolates the protobuf
  descriptor-build path that the cache targets.
- Benchmarks were re-run against `main` by copying
  `pkg/kafka/protobuf_internal_test.go` (added by this PR) onto a
  `d87e394` checkout. Benchmarks themselves only read `*Schema`
  inputs, so this does not influence the BEFORE numbers.

## Environment

- Host: Apple M3 Pro, 18 GiB RAM, macOS Tahoe
- Go: 1.26.0 (k6 builds switch to 1.26.4 via toolchain directive)
- k6: v1.7.1
- Kafka: lensesio/fast-data-dev 3.9.0 (Kafka 3.9.0, Schema Registry 7.x)
- librdkafka: 2.14.2 (Homebrew)
