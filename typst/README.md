# Typst — AEL specification

Verified AEL specification for the [Typst](https://github.com/typst/typst) typesetting compiler workspace ([open in Workbench](https://ael.sh/w/typst)).

- **Upstream repository:** `typst/typst`
- **Pinned commit:** `1af45c67` (`typst` v0.15.1)
- **Verification status:** `0 errors, 0 warnings`, `3,761/3,761` public source symbols covered (`100%`), `107/107` verifiers resolved (unit tests, CLI smoke tests, `.typ` integration suite, Miri, and fuzz targets), `0` `--depth` phase advisories, `.ael/ael.lock` in sync.

## Spec overview

| Metric | Count |
| --- | --- |
| Total entities (all 13 core kinds) | 191 |
| Components (36 internal, 4 external via `impl.Bind.packages`) | 40 |
| Operations (`pre`: 13, `post`: 51, `errors`: 31, `effects`: 6) | 51 |
| States (6 phased state machines, 20 transitions) | 11 |
| Invariants (safety, liveness, consistency, security, budget) | 21 |
| Decisions (all with concrete `rejected_alternatives`) | 13 |
| Configs (3 language features, 15 Cargo features) | 18 |
| Requirements / Interfaces / Flows | 8 / 8 / 6 |
| Assumptions / Constraints / Tradeoffs / Measures | 4 / 5 / 4 / 2 |
| Enforced `forbids` edges / `uses` edges | 88 / 341 |
| Locked code anchors (signatures / files) | 172 / 6 |
| Resolved verifiers | 107 |
| Repo-local `ext.*` typed instances | 59 |

### File layout

- `.ael/ext/typst.k` — Typst-specific extension schemas and compile-time KCL `check:` rules.
- `.ael/system.k` — Workspace logical containers (`compiler`, `exporters`, `foundation`), the `typst` facade (`compile`, `trace`, `ROUTINES`), external dependencies (`comemo`, `wasmi`, `krilla`, `host_services`), requirements, constraints, measures, assumptions, interfaces, experimental language features, and cross-cutting decisions, tradeoffs, and flows.
- `.ael/foundation/foundation.k` — Leaf crates (`typst-macros`, `typst-utils` with `PicoStr` interning and `full` feature, and `typst-timing` with lock-releasing Chrome Trace export and `wasm` feature).
- `.ael/syntax/syntax.k` — `typst-syntax` error-tolerant lexer/parser, untyped CST with typed AST view, incremental reparser, ordered span numbering, and 256-level depth bound.
- `.ael/eval/eval.k` — `typst-eval` memoized tree-walking interpreter, value-capturing closures, string evaluation, and cyclic-import rejection.
- `.ael/library/library.k` — `typst-library` root, `engine` (`Engine`, `Route`, `Sink`, `Routines`), `foundations` (`Value` size budget, Miri-checked raw `Content`, sandboxed `wasmi` plugin pool/transitions), and `introspection` (convergence diagnosis).
- `.ael/library/content.k` — Standard library content modules (`model`, `text`, `math_model`, `visualize`, `layout_model`, `loading`).
- `.ael/realize/realize.k` — `typst-realize` show-rule application, grouping, and space collapsing.
- `.ael/layout/layout.k` — `typst-layout` root (`PagedDocument`, native rules) and internal layouters (`layout_pages`, `layout_flow`, `layout_inline`, `layout_grid`, `layout_math`).
- `.ael/export/export.k` — Exporters (`typst-html` + MathML/raw routines, `typst-pdf` + `pdf_tags` structure tree and PDF/A & PDF/UA validation, `typst-svg`, `typst-render`, `typst-bundle`).
- `.ael/ide/ide.k` — `typst-ide` (`IdeWorld`, `autocomplete`, `tooltip`, `definition`, `jump_from_click`/`jump_from_cursor`, and compiler-trace-backed expression analysis).
- `.ael/host/kit.k` — `typst-kit` zero-default Cargo features, `FileStore`/`FileSlot` 3-state cache, atomic `FsPackages::store`, `FsRoot` path containment, `Watcher`, and `HttpServer` SSE live reload.
- `.ael/host/cli.k` — `typst-cli` (`SystemWorld`, `compile`, `watch` with `comemo::evict(10)`, `eval`, `query`, `init` template confinement, CLI Cargo features) and the VS Code `test_helper` extension.

## Typst extension vocabulary (`.ael/ext/typst.k`)

59 entities (38 operations, 3 invariants, 18 configs) instantiate six Typst-native schemas with compile-time KCL `check:` enforcement:

| Schema | Base kind | Instances | Enforced compile-time checks |
| --- | --- | ---: | --- |
| `ext.PhaseOp` | `ael.Operation` | 26 | Enforces pipeline `phase`, requires `tracked_inputs` on memoized ops, forbids `direct_host` access on memoized or non-host ops, enforces `error_nodes` on parse ops, restricts export `input_repr`, and requires `post`. |
| `ext.RoutineOp` | `ael.Operation` | 7 | Covers all 7 `Routines` table slots; requires `routines_table` interface, non-empty `called_from` excluding `implemented_in`, and caller-side `pre`. |
| `ext.ExportOp` | `ael.Operation` | 5 | Enforces HTML consumes `HtmlDocument`/`Bundle` (never frames), paged formats consume `PagedDocument`/`Page`, standards-validating exporters list `standards` and `errors`, and all declare `post`. |
| `ext.BoundedRecursion` | `ael.Invariant` | 3 | Requires positive `limit`, non-empty `limit_symbol`, and quoted user-facing diagnostic `message` (`MAX_DEPTH`, `Route::MAX_CALL_DEPTH`, `MAX_ITERS`). |
| `ext.LanguageFeature` | `ael.Config` | 3 | Enforces `set_at == "boot"`, `values == ["off", "on"]`, and `default == "off"` for in-development `typst_library::Feature` flags (`html`, `bundle`, `a11y-extras`). |
| `ext.CargoFeature` | `ael.Config` | 15 | Enforces `set_at == "compile"`, `values == ["off", "on"]`, `default` matching `in_default_set`, and non-empty `cargo_feature`. |

## How to verify

Clone `typst/typst` at commit `1af45c67`, copy `.ael/` into the repository root, and run:

```bash
git clone https://github.com/typst/typst.git
cd typst
git checkout 1af45c6794f447ea298468aaf4fe651997987d3d
cp -r /path/to/ael-examples/typst/.ael .

ael check --strict --depth
ael contract crates/typst-library/src/foundations/plugin.rs
```
