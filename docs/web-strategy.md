# Web Strategy

- **Phase:** 6 decision
- **Status:** Out of scope for kernel artifacts
- **Decision:** Keep web support separate from the protected kernel package

---

## 1. Why Kernel Modules Do Not Work on Web

Flutter web compiles with `dart2js` or `dart2wasm`. Neither consumes `.dill` kernel modules. A web build does not link a vendor kernel during application compilation.

`app build` rejects `flutter build web` for this reason.

---

## 2. Options Evaluated

### Precompiled JavaScript module

The vendor compiles a library to JavaScript and exposes an API shim. Challenges:

- module/API ABI design;
- JS interop and asynchronous boundaries;
- tree shaking and symbol visibility;
- browser/debug tooling exposes code;
- package/registry format.

### WebAssembly module

The vendor compiles to Wasm/WasmGC and exposes a JS interop shim. Challenges:

- WasmGC/browser support and Flutter web integration;
- memory/object model boundaries;
- async and exception translation;
- toolchain maturity and version coupling.

### Compile-time source composition

The vendor ships source or an obfuscated source form, which defeats the primary goal.

---

## 3. Decision

- Web remains unsupported for `dart-kernel-module` packages.
- The manifest and `app build` report web as unsupported.
- A future separate track can evaluate a JS/Wasm artifact format with an explicit API shim.
- Do not silently fall back to source distribution.

---

## 4. Acceptance Criteria for a Future Web Track

1. The consumer uses a normal web build.
2. The vendor implementation is not shipped as readable source.
3. The public API is explicit and enforced.
4. The artifact is versioned and integrity-checked.
5. Debug/source-map behavior is documented.
