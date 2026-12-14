# typst-cli (the `typst` binary) and the VS Code reference-test helper extension.

import ael
import ael.impl
import ael.ref
import ext

# ===================================================================
# cli
# ===================================================================

ael.Component("cli") {
    title = "Typst CLI"
    runtime = "cli_binary"
    statement = "The `typst` executable: builds `SystemWorld` on top of `typst-kit`, registers all exporters, and implements `compile`, `watch`, `eval`, `query`, `init`, `fonts`, `completions`, `info`, and optional `update`."
    implements = [ref.interface("world_trait")]
    consumes = [ref.interface("compile_api"), ref.interface("pdf_output")]
    satisfies = [ref.requirement("cli_workflows"), ref.requirement("typeset_paged_documents"), ref.requirement("accessible_pdf")]
    uses = [
        ael.Use(ref.component("typst")) { purpose = "Invokes `typst::compile` and imports re-exported library, syntax, and diagnostics types." }
        ael.Use(ref.component("eval")) { purpose = "Evaluates CLI expressions (`typst eval`) and legacy selectors (`typst query`) via `eval_string`." }
        ael.Use(ref.component("layout")) { purpose = "Compiles `PagedDocument`." }
        ael.Use(ref.component("html")) { purpose = "Registers `typst_html::FORMAT` and encodes HTML output." }
        ael.Use(ref.component("pdf")) { purpose = "Registers `typst_pdf::FORMAT`, validates CLI standards flags, and exports PDF bytes." }
        ael.Use(ref.component("svg")) { purpose = "Registers `typst_svg::FORMAT` and exports SVG pages." }
        ael.Use(ref.component("render")) { purpose = "Registers `typst_render::FORMAT` and renders PNG pages." }
        ael.Use(ref.component("bundle")) { purpose = "Registers `typst_bundle::FORMAT` and exports multi-file bundles." }
        ael.Use(ref.component("kit")) { purpose = "Uses `FileStore`, `FontStore`, `SystemPackages`, `Watcher`, `HttpServer`, `Time`, `Timer`, and `diagnostics`." }
        ael.Use(ref.component("utils")) { purpose = "Uses `LazyHash`, `Scalar`, `format_duration`, and version helpers." }
        ael.Use(ref.component("comemo")) { purpose = "Tracks inputs for `eval_string` and calls `comemo::evict(10)` in `watch`." }
    ]
    forbids = [
        ael.Forbid(ref.component("realize")) { reason = "The CLI invokes compilation through `typst::compile` and never calls realization directly.", per = [ref.decision("four_phase_pipeline")] }
        ael.Forbid(ref.component("ide")) { reason = "The CLI is a batch/watch compiler binary; editor intelligence lives in typst-ide and external language servers." }
        ael.Forbid(ref.component("test_helper")) { reason = "The VS Code test helper is development tooling outside the Rust workspace." }
    ]
    preserves = [ref.invariant("template_scaffold_confined")]
}

impl.Bind(ref.component("cli")) {
    owns = [impl.glob("crates/typst-cli/**", purpose = "CLI argument parsing, SystemWorld, subcommands, and smoke tests.")]
    code = [
        impl.symbol("main", file = "crates/typst-cli/src/main.rs", purpose = "Resets SIGPIPE, dispatches subcommands, and prints top-level errors/hints.")
        impl.symbol("SystemWorld", file = "crates/typst-cli/src/world.rs", purpose = "OS-backed `World` and `DiagnosticWorld` combining `FileStore`, lazy `FontStore`, and `Time`.")
    ]
}

# ===================================================================
# CLI Cargo features
# ===================================================================

ext.CargoFeature(ref.component("cli"), "cli_embedded_fonts") {
    title = "CLI embedded fonts feature"
    cargo_feature = "embedded-fonts"
    in_default_set = True
    set_at = "compile"
    values = ["off", "on"]
    default = "on"
    enables = ["typst-kit/embedded-fonts"]
    statement = "Embeds default fonts (Libertinus Serif, New Computer Modern, DejaVu Sans Mono) into the `typst` binary."
}

ext.CargoFeature(ref.component("cli"), "cli_http_server") {
    title = "CLI live HTTP server feature"
    cargo_feature = "http-server"
    in_default_set = True
    set_at = "compile"
    values = ["off", "on"]
    default = "on"
    enables = ["typst-kit/http-server"]
    statement = "Enables the built-in localhost live-reload server during `typst watch` for HTML and bundle output."
}

ext.CargoFeature(ref.component("cli"), "cli_self_update") {
    title = "CLI self-update feature"
    cargo_feature = "self-update"
    in_default_set = False
    set_at = "compile"
    values = ["off", "on"]
    default = "off"
    enables = ["dep:self-replace", "dep:xz2", "dep:zip"]
    statement = "Allows `typst update` to replace the running binary from GitHub releases; off by default for package-manager builds."
}

ext.CargoFeature(ref.component("cli"), "cli_vendor_openssl") {
    title = "CLI vendored OpenSSL feature"
    cargo_feature = "vendor-openssl"
    in_default_set = False
    set_at = "compile"
    values = ["off", "on"]
    default = "off"
    enables = ["typst-kit/vendor-openssl"]
    statement = "Vendors OpenSSL into `typst-kit`'s downloader for portable Linux release binaries."
}

# ===================================================================
# State
# ===================================================================

ael.State(ref.component("cli"), "system_world") {
    title = "SystemWorld state"
    form = "model"
    persistence = "memory"
    access = "owner_only"
    concurrency = "single_owner"
    statement = "Per-session OS world holding the configured `Library`, lazily scanned `FontStore`, `FileStore<SystemFiles>`, and fixed or per-compilation `Time`."
    phases = ["ready", "compiled", "reset"]
    transitions = [
        ael.Transition {
            from = "ready"
            to = "compiled"
            via = [ref.component("cli").operation("compile_command"), ref.component("cli").operation("watch_command")]
            condition = "Compilation accesses sources, files, fonts, and `today`, populating `FileStore` slots and dependencies."
        }
        ael.Transition {
            from = "compiled"
            to = "reset"
            via = [ref.component("cli").operation("watch_command")]
            condition = "`SystemWorld::reset` marks file slots stale and clears non-fixed `Time` before the next watch iteration."
        }
        ael.Transition {
            from = "reset"
            to = "compiled"
            via = [ref.component("cli").operation("watch_command")]
            condition = "Next watch cycle recompiles against updated files while reusing stale `Source` trees in place."
        }
    ]
}

impl.Bind(ref.component("cli").state("system_world")) {
    code = [
        impl.symbol("SystemWorld::new", file = "crates/typst-cli/src/world.rs", purpose = "Builds the library with all 5 formats, configures rayon threads, and sets up `FileStore` and `Time`.")
        impl.symbol("SystemWorld::reset", file = "crates/typst-cli/src/world.rs", purpose = "Resets file slots and system clock between watch runs.")
    ]
}

# ===================================================================
# Operations
# ===================================================================

ext.PhaseOp(ref.component("cli"), "compile_command") {
    title = "CLI compile"
    phase = "host"
    input_repr = "CompileCommand + filesystem"
    output_repr = "PDF | PNG | SVG | HTML | Bundle files + diagnostics"
    world_access = "direct_host"
    failure_mode = "host_error"
    statement = "Validates CLI flags (output format inference, PDF standards/tagging compatibility, stdout conflicts), builds `SystemWorld`, compiles, exports, and optionally writes dependency files."
    calls = [
        ref.component("typst").operation("compile")
        ref.component("pdf").operation("export_pdf")
        ref.component("svg").operation("export_svg")
        ref.component("render").operation("render_png")
        ref.component("html").operation("encode_html")
        ref.component("bundle").operation("export_bundle")
        ref.component("kit").operation("load_file")
    ]
    reads = [ref.component("cli").state("system_world")]
    writes = [ref.component("cli").state("system_world")]
    post = [
        "Sets process exit code to failure on compile or export errors while still printing diagnostics."
        "Writes `--deps` files when configured."
    ]
    errors = {
        InvalidFlags = "Unknown output format extension, stdout conflicts, or incompatible `--pages` + `--pdf-tagged` / accessible PDF standard flags."
        WorldError = "Input file or `--root` directory not found, path escapes root, or invalid creation timestamp."
        ExportWriteError = "Writing exported bytes to disk or stdout failed."
    }
    satisfies = [ref.requirement("cli_workflows"), ref.requirement("typeset_paged_documents"), ref.requirement("accessible_pdf")]
}

impl.Bind(ref.component("cli").operation("compile_command")) {
    code = [
        impl.symbol("compile", file = "crates/typst-cli/src/compile.rs", purpose = "Entry point for `typst compile`.")
        impl.symbol("compile_once", file = "crates/typst-cli/src/compile.rs", purpose = "Compiles, exports, prints diagnostics, opens output, and writes deps.")
        impl.symbol("CompileConfig::new", file = "crates/typst-cli/src/compile.rs", purpose = "Validates and preprocesses compile flags.")
    ]
    verified_by = [
        impl.symbol("test_compile_pdf", purpose = "Compiles a Typst file to PDF.")
        impl.symbol("test_compile_pdf_version", purpose = "Checks PDF version flag validation and output.")
        impl.symbol("test_deps", purpose = "Checks `--deps` emits input and image dependencies.")
        impl.symbol("test_compile_png_default_ppi", purpose = "Checks default PNG export PPI.")
    ]
}

ext.PhaseOp(ref.component("cli"), "watch_command") {
    title = "CLI watch"
    phase = "host"
    input_repr = "WatchCommand + filesystem events"
    output_repr = "recompiled outputs + live HTTP reload"
    world_access = "direct_host"
    failure_mode = "host_error"
    statement = "Runs an infinite incremental compile-watch loop: eagerly scans fonts for paged targets, waits for missing inputs or dependency changes via `Watcher`, resets `SystemWorld`, recompiles, and evicts stale `comemo` entries."
    calls = [
        ref.component("cli").operation("compile_command")
        ref.component("kit").operation("watch_dependencies")
        ref.component("kit").operation("serve_live_http")
    ]
    reads = [ref.component("cli").state("system_world")]
    writes = [ref.component("cli").state("system_world")]
    post = [
        "Updates `Watcher` with `world.dependencies()` after each compilation."
        "Calls `comemo::evict(10)` after every cycle to bound cache memory."
    ]
    errors = {
        StdoutWatch = "Writing document or dependencies to stdout is rejected in watch mode."
        WatcherError = "Setting up or polling the OS file watcher failed."
    }
    satisfies = [ref.requirement("cli_workflows"), ref.requirement("incremental_recompilation")]
}

impl.Bind(ref.component("cli").operation("watch_command")) {
    code = [impl.symbol("watch", file = "crates/typst-cli/src/watch.rs", purpose = "Incremental watch loop with `Watcher`, `SystemWorld::reset`, and `comemo::evict(10)`.")]
}

ext.PhaseOp(ref.component("cli"), "eval_command") {
    title = "CLI eval"
    phase = "host"
    input_repr = "EvalCommand + expression"
    output_repr = "JSON | YAML | raw bytes"
    world_access = "direct_host"
    failure_mode = "host_error"
    statement = "Compiles the optional `--in` document to obtain its introspector, evaluates a Typst code expression against it using `eval_string` with mapped spans, and serializes the resulting `Value`."
    calls = [ref.component("typst").operation("compile"), ref.component("eval").operation("eval_string")]
    post = [
        "Diagnostics inside the expression point accurately into `<input-expression>`."
        "`--format=raw` writes only `str` or `bytes` values and rejects other types with a hint."
    ]
    errors = {
        InvalidFormat = "Output format cannot be inferred or `--format=raw` received a non-string/non-bytes value."
        EvalError = "Compiling the input document or evaluating the expression failed."
    }
    satisfies = [ref.requirement("cli_workflows")]
}

impl.Bind(ref.component("cli").operation("eval_command")) {
    code = [
        impl.symbol("eval", file = "crates/typst-cli/src/eval.rs", purpose = "Entry point for `typst eval`.")
        impl.symbol("evaluate_expression", file = "crates/typst-cli/src/eval.rs", purpose = "Evaluates the expression in code mode against the compiled document's introspector.")
    ]
    verified_by = [
        impl.symbol("test_eval", purpose = "Evaluates expressions with and without an input document.")
        impl.symbol("test_eval_format", purpose = "Checks JSON, YAML, and raw serialization.")
        impl.symbol("test_eval_output", purpose = "Checks writing eval output to a file.")
        impl.symbol("test_eval_infer_format", purpose = "Checks format inference from output file extension.")
    ]
}

ext.PhaseOp(ref.component("cli"), "query_command") {
    title = "CLI query (deprecated)"
    phase = "host"
    input_repr = "QueryCommand + selector"
    output_repr = "JSON | YAML element list"
    world_access = "direct_host"
    failure_mode = "host_error"
    statement = "Compiles a document, evaluates a selector string, queries the introspector, formats matching elements as JSON or YAML, and emits a deprecation warning recommending `typst eval`."
    calls = [ref.component("typst").operation("compile"), ref.component("eval").operation("eval_string")]
    post = ["Always appends a deprecation warning showing the equivalent `typst eval` command."]
    errors = {
        InvalidSelector = "Selector expression failed to evaluate or did not cast to `LocatableSelector`."
        CountMismatch = "`--one` was passed when zero or multiple elements matched."
    }
    satisfies = [ref.requirement("cli_workflows")]
}

impl.Bind(ref.component("cli").operation("query_command")) {
    code = [
        impl.symbol("query", file = "crates/typst-cli/src/query.rs", purpose = "Entry point for `typst query`.")
        impl.symbol("retrieve", file = "crates/typst-cli/src/query.rs", purpose = "Evaluates selector and queries the introspector.")
    ]
}

ext.PhaseOp(ref.component("cli"), "init_command") {
    title = "CLI init project from template"
    phase = "host"
    input_repr = "InitCommand + template spec"
    output_repr = "scaffolded project directory"
    world_access = "direct_host"
    failure_mode = "host_error"
    statement = "Resolves a template package (inferring latest version when omitted), validates its `typst.toml` manifest, verifies `template.path` stays inside the package root, and copies template files into a new project directory."
    calls = [ref.component("kit").operation("obtain_package")]
    post = ["Refuses to overwrite an existing project directory."]
    errors = {
        NotATemplate = "The resolved package manifest has no `[template]` section."
        ManifestInvalid = "The manifest is malformed, mismatches the spec, or its template path escapes the package root."
        DirectoryExists = "The target project directory already exists."
    }
    satisfies = [ref.requirement("cli_workflows"), ref.requirement("package_imports")]
    preserves = [ref.invariant("template_scaffold_confined")]
}

impl.Bind(ref.component("cli").operation("init_command")) {
    code = [
        impl.symbol("init", file = "crates/typst-cli/src/init.rs", purpose = "Resolves package spec, validates manifest, and scaffolds project.")
        impl.symbol("scaffold_project", file = "crates/typst-cli/src/init.rs", purpose = "Realizes `template.path` inside the package root and copies into a new directory.")
    ]
    verified_by = [
        impl.symbol("test_template_path_escapes", purpose = "Rejects a template manifest whose path escapes the package root.")
        impl.symbol("test_template_path_absolute", purpose = "Scaffolds a project from a root-relative `/template` path inside the package.")
    ]
}

ael.Invariant("template_scaffold_confined") {
    title = "Template scaffolding stays inside package root"
    category = "security"
    statement = "`typst init` validates the package manifest and realizes `template.path` through `VirtualPath::realize` against the package directory so a malicious template cannot copy files from outside its package."
    scope = [ref.component("cli")]
}

impl.Bind(ref.invariant("template_scaffold_confined")) {
    verified_by = [
        impl.symbol("test_template_path_escapes", purpose = "Expects `package manifest is malformed (path escapes root)` for `../escaping`.")
        impl.symbol("test_template_path_absolute", purpose = "Verifies `/template` resolves inside the package root, not filesystem `/`.")
    ]
}

ael.Flow("watch_loop") {
    title = "Watch and incremental recompile loop"
    mode = "loop"
    trigger = ref.component("cli").operation("watch_command")
    watches = [ref.component("cli").state("system_world")]
    statement = "Compiles once, watches all accessed files, waits for batched changes, resets `SystemWorld` preserving stale `Source`s, recompiles, and evicts old `comemo` entries."
    steps = [
        ael.Step(ref.component("cli").operation("compile_command")) { action = "Compiles, exports, and pushes updates to the live HTTP server when enabled." }
        ael.Step(ref.component("kit").operation("watch_dependencies")) { action = "Updates watched dependency paths and blocks until a relevant change occurs." }
        ael.Step(ref.component("cli").operation("watch_command")) { action = "Resets `SystemWorld` and evicts `comemo` entries older than 10 iterations." }
    ]
    satisfies = [ref.requirement("cli_workflows"), ref.requirement("incremental_recompilation")]
}

ael.Decision("cli_evicts_comemo_each_watch_cycle") {
    title = "Bounded comemo cache eviction in watch mode"
    statement = "`typst watch` calls `comemo::evict(10)` at the end of every watch cycle instead of keeping cached entries forever."
    rationale = "Long-running watch sessions accumulate unused memoized layouts and ASTs across edits; evicting entries unused for 10 cycles keeps memory bounded without harming incremental speed."
    governs = [ref.component("cli")]
    motivated_by = [ref.requirement("incremental_recompilation")]
    rejected_alternatives = {
        never_evict = "Unbounded cache growth leaks memory in long editing sessions."
        evict_every_cycle = "Evicting at age 0 discards results needed when reverting an edit or bouncing between states."
    }
}

# ===================================================================
# test_helper (VS Code dev extension outside the Rust workspace)
# ===================================================================

ael.Component("test_helper") {
    title = "VS Code test helper"
    visibility = "internal"
    runtime = "vscode_extension_node"
    statement = "Development-only VS Code extension adding inline View/Run/Save/Terminal code lenses on `.typ` suite tests and a WebView comparing live vs reference PNG, SVG, HTML, and PDF tag outputs."
    forbids = [
        ael.Forbid(ref.component("compiler")) { reason = "test-helper is a standalone TypeScript VS Code extension that invokes `cargo test` as a subprocess." }
        ael.Forbid(ref.component("exporters")) { reason = "test-helper never links Rust exporter crates." }
        ael.Forbid(ref.component("foundation")) { reason = "test-helper never links Rust foundation crates." }
        ael.Forbid(ref.component("ide")) { reason = "test-helper is a test-suite viewer, separate from typst-ide." }
        ael.Forbid(ref.component("kit")) { reason = "test-helper never links typst-kit." }
        ael.Forbid(ref.component("cli")) { reason = "test-helper invokes cargo test directly rather than importing typst-cli." }
    ]
}

impl.Bind(ref.component("test_helper")) {
    owns = [impl.glob("tools/test-helper/**", purpose = "VS Code extension for running and previewing Typst suite tests.")]
    code = [
        impl.symbol("activate", file = "tools/test-helper/src/extension.ts", purpose = "Registers `.typ` code lenses and preview WebView commands.")
        impl.symbol("deactivate", file = "tools/test-helper/src/extension.ts", purpose = "Extension teardown hook.")
    ]
}
