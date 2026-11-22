# Pure Dart Strategy

- **Phase:** 6 decision
- **Status:** Separate track
- **Decision:** Do not claim stock pure-Dart consumption yet

---

## 1. Current State

The kernel-module pipeline targets Flutter AOT. Pure Dart has related but distinct constraints:

- `dart run` uses JIT/incremental compilation and does not expose `--import-dill`.
- `dart compile exe` and `dart compile aot-snapshot` compile a complete program, not a reusable library module.
- `dart compile kernel` can produce a kernel, but there is no standard package-level import-dill workflow for consumers.

---

## 2. Possible Tool-Owned Pipeline

A future pure Dart build command could:

1. compile the consumer program with `--import-dill` and a build-only package config;
2. concatenate vendor kernel components;
3. run whole-program AOT transformations;
4. invoke `gen_snapshot` / `dart compile` for the target.

This can work for **AOT executables**, not for hot-reload development.

---

## 3. Decisions

- Keep pure Dart AOT out of the current MVP.
- Do not support `dart run` with protected kernels; debug/incremental is unsupported for the same reason as Flutter debug.
- A future track can provide `dart_sdk_protector app build --target vm` for AOT executables and server SDKs.
- Web is handled separately.
