# Repository Structure

```text
dart_sdk_protector/
├── README.md               # Project overview, architecture, and quickstart
├── SPECS.md                # Comprehensive technical and product specification
├── PLANS.md                # Milestone breakdown and implementation roadmap
├── PLAN_PROGRESS.md        # Phase status and progress log
├── CONSTRAINTS.md          # Technical, security, and operational boundaries
├── docs/
│   ├── installation.md
│   ├── quickstart.md
│   ├── configuration.md
│   ├── publishing.md
│   ├── private-registry.md
│   ├── consumer-integration.md
│   ├── licensing.md
│   ├── troubleshooting.md
│   ├── versioning.md
│   ├── ci.md
│   ├── protection.md
│   ├── kernel-ast-transformer.md
│   ├── plugin-sdks.md
│   ├── feasibility.md
│   ├── stock-build-integration.md
│   ├── aot-independent-libraries.md
│   ├── web-strategy.md
│   ├── pure-dart-strategy.md
│   ├── beta-0.0.1.md
│   ├── roadmap.md
│   └── repository-structure.md
├── examples/
│   ├── README.md           # Example catalog and suggested order
│   ├── basic_sdk/          # Protected SDK with public/private split
│   ├── consumer_app/       # Flutter app consuming the protected SDK
│   ├── server_side_sdk/    # Thin client with server-side business logic
│   ├── licensing/          # Reference license client/server example
│   └── vendor_ci/          # Vendor release workflow template
├── tool/
│   └── patches/            # Proposed Flutter tool patch
├── third_party/
│   └── kernel/             # Vendored Dart SDK kernel AST package
├── lib/
│   └── src/                # CLI, API analyzer, kernel, packaging, consumer, licensing
└── test/
    ├── fixtures/
    │   ├── protected_sdk/  # Vendor and packaged SDK integration fixture
│   └── plugin_sdk/     # Plugin-aware packaging fixture
    └── ...                 # Unit and integration tests
```

## Directory roles

- `docs/` contains all written guides, research reports, and decisions.
- `examples/` contains runnable vendor, consumer, server-side, and licensing examples.
- `test/fixtures/protected_sdk/` contains the internal vendor and packaged SDK integration fixture.
- `tool/` contains patch proposals and development helpers.
- `third_party/kernel/` contains the vendored Dart SDK kernel AST package used by symbol renaming.
- `lib/src/` contains the CLI, analyzer, kernel compiler, packager, consumer integration, and optional licensing contract.
- `test/` mirrors the library areas and includes end-to-end integration tests.
