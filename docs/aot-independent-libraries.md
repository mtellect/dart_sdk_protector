# Independently Linkable AOT Libraries

- **Phase:** 6 research
- **Status:** No-go for the current toolchain
- **Decision:** Keep kernel-module distribution; do not claim native-framework equivalence

---

## 1. Question

Can a vendor compile a Dart library to an AOT artifact that an existing Flutter application can load and link independently, like an Android AAR or an iOS framework?

---

## 2. Findings

### `gen_snapshot` has no library mode

The installed `gen_snapshot` supports:

- `core` snapshots;
- `app-aot-assembly`;
- `app-aot-elf`;
- `app-aot-macho-dylib`;
- `app-aot-pecoff-obj`.

Every AOT kind is an **application snapshot**, not an independently linkable library. The input is a complete Dart kernel with whole-program transformations applied.

### AOT is whole-program

The AOT pipeline performs:

- mixin deduplication;
- unreachable code elimination;
- global type flow analysis / rapid type analysis;
- call-site annotation;
- obfuscation prohibitions;
- deferred-loading transformation.

These transformations assume a complete component and a closed world. A separately compiled library would need an ABI and a linker capable of resolving against the host app's component.

### Loading units are not independent libraries

Flutter's deferred-component support loads additional snapshot data/instructions by loading-unit ID through `Dart_DeferredLoadComplete`. Those loading units are produced from the same application compilation and share the app's snapshot/class tables.

`Dart_LoadELF` loads one VM + isolate snapshot for the application. It is not a general-purpose plugin loader.

### Kernel concatenation works; native linking does not

The validated pipeline is:

1. compile the consumer app with `--import-dill`;
2. concatenate the consumer kernel component and vendor kernel components;
3. run whole-program AOT transformations with `--from-dill`;
4. run `gen_snapshot`.

This works because the final AOT translation still sees one complete program.

---

## 3. What True Independent AOT Would Require

- A stable or remappable class-ID/object-layout ABI.
- Cross-component symbol resolution and relocation.
- Loading-unit registration with the VM isolate group.
- Compiler support for separately compiled modules and late linking.
- Engine APIs for downloading, verifying, and loading external AOT libraries.
- Compatibility rules for Dart/Flutter/engine versions.
- Platform constraints (especially iOS code signing and executable memory rules).

This is a compiler/VM/engine project, not a packaging feature.

---

## 4. Decision

- Do not pursue independently linkable AOT libraries in the current roadmap.
- Continue with kernel modules, which provide JAR/AAR-level source removal and compiled distribution.
- If pursued later, start with a Dart VM/compiler prototype for external loading units and a written ABI proposal before any engine work.

---

## 5. Alternatives Considered

| Option | Verdict |
| --- | --- |
| Kernel module + two-phase AOT | Working today |
| Deferred component as vendor SDK | Requires app-specific compilation |
| Native shared library embedding the Dart VM | Custom runtime; out of scope |
| Separate executable + IPC | Not viable on iOS; not a Dart API |
| JS/Wasm module | Separate web strategy |
