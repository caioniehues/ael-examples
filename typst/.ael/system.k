# Typst workspace: system-level intent, the four-phase compiler pipeline, crate boundaries, and cross-cutting flows.

import ael
import ael.impl
import ael.ref
import ext

# ===================================================================
# Requirements
# ===================================================================

ael.Requirement("typeset_paged_documents") {
    title = "Typeset paged documents"
    statement = "Compiles Typst markup and its imported files, images, data, and fonts into paged documents exported as PDF, PNG, or SVG."
}

ael.Requirement("export_html") {
    title = "Export HTML"
    statement = "Compiles Typst markup into semantic HTML when the in-development `html` feature is enabled."
    description = "HTML export is experimental: without the feature, compiling the HTML target fails; with it, every compilation warns that the output may change at any time."
}

ael.Requirement("incremental_recompilation") {
    title = "Incremental recompilation"
    statement = "Recompiles a previously compiled document much faster than from scratch by reusing memoized parse, evaluation, and layout results."
    description = "`docs/dev/architecture.md`: the compiler is written with incrementality in mind on top of `comemo`; `typst watch` and language servers depend on it."
}

ael.Requirement("ide_services") {
    title = "IDE services"
    statement = "Provides autocompletion, hover tooltips, go-to-definition, and source/preview jumps for editors and language servers embedding the compiler."
}

ael.Requirement("package_imports") {
    title = "Package imports"
    statement = "Resolves `#import \"@namespace/name:version\"` from a local package data directory or, for the `preview` namespace, by downloading from Typst Universe into a local cache."
}

ael.Requirement("wasm_plugins") {
    title = "WebAssembly plugins"
    statement = "Loads WebAssembly modules that follow the wasm-minimal-protocol and exposes their exported functions as Typst functions over byte buffers."
}

ael.Requirement("cli_workflows") {
    title = "CLI workflows"
    statement = "The `typst` binary compiles, watches, queries, and evaluates documents, lists fonts, and scaffolds projects from templates."
}

ael.Requirement("accessible_pdf") {
    title = "Accessible, standards-conformant PDF"
    statement = "Exports tagged PDF and validates output against requested PDF/A and PDF/UA standards, failing with diagnostics when the document cannot conform."
}

# ===================================================================
# Constraints
# ===================================================================

ael.Constraint("msrv_1_92") {
    title = "MSRV 1.92"
    category = "platform"
    statement = "Every workspace crate builds on Rust 1.92, the workspace `rust-version`, which the CI `min-version` job checks with `cargo check --workspace --all-targets --all-features`."
    scope = [ref.component("compiler"), ref.component("exporters"), ref.component("foundation"), ref.component("ide"), ref.component("kit"), ref.component("cli")]
}

ael.Constraint("ci_32_bit_target") {
    title = "32-bit targets supported"
    category = "platform"
    statement = "The full workspace test suite passes on `i686-unknown-linux-gnu` in addition to 64-bit Linux and Windows."
    description = "Size assertions and bit-packed encodings (spans, values, small bitsets) must hold on 32-bit pointers."
    scope = [ref.component("compiler"), ref.component("exporters"), ref.component("foundation")]
}

ael.Constraint("wasm32_compiler") {
    title = "Compiler builds for wasm32"
    category = "platform"
    statement = "The compiler crates build for `wasm32` so that the web app and browser integrations can embed them."
    description = "`typst-eval` pulls in `stacker` only on non-wasm32 targets and `typst-timing` has a `wasm` feature that reads the browser `Performance` clock; host-only dependencies (network, file watching, HTTP server) stay in `typst-kit`."
    scope = [ref.component("compiler"), ref.component("timing")]
}

ael.Constraint("lean_syntax_crate") {
    title = "Lean syntax crate"
    category = "compatibility"
    statement = "`typst-syntax` builds with `typst-utils` minus its `full` feature, and CI runs clippy on `typst-timing`, `typst-utils`, and `typst-syntax` with `--no-default-features`."
    description = "`typst-utils/Cargo.toml`: \"`typst-syntax` can be useful independently from the remaining compiler, so we want to keep it reasonably lean.\""
    scope = [ref.component("syntax"), ref.component("utils"), ref.component("timing")]
}

ael.Constraint("miri_checked_unsafe") {
    title = "Miri-checked unsafe content storage"
    category = "policy"
    statement = "CI runs `cargo miri test -p typst-library test_miri` so the unsafe raw content representation is checked for undefined behavior."
    scope = [ref.component("foundations")]
}

# ===================================================================
# Measures
# ===================================================================

ael.Measure("introspection_iterations") {
    title = "Introspection iterations"
    unit = "iterations"
    statement = "Number of layout passes the compiler runs before it accepts the document or reports non-convergence."
    scope = [ref.component("typst"), ref.component("introspection")]
}

impl.Bind(ref.measure("introspection_iterations")) {
    verified_by = [impl.file("tests/suite/introspection/convergence.typ", purpose = "Expects `document did not converge within five attempts` with the per-run observed values for documents that never stabilize.")]
}

ael.Measure("value_size") {
    title = "Value size"
    unit = "bytes"
    statement = "In-memory size of the dynamic `Value` enum that every evaluated expression produces."
    scope = [ref.component("foundations")]
}

impl.Bind(ref.measure("value_size")) {
    verified_by = [impl.symbol("test_value_size", purpose = "Asserts `size_of::<Value>() <= 32`.")]
}

# ===================================================================
# Assumptions
# ===================================================================

ael.Assumption("world_loads_are_cached") {
    title = "World loads are cached"
    statement = "Host `World` implementations cache `source`, `file`, and `font` loads so repeated calls with the same argument are cheap."
    description = "`typst_library::World` docs: the compiler does not cache itself because the world knows better when something can change."
    if_broken = "Every tracked World call during comemo validation and every iteration re-reads from disk, and recompilation loses most of its speed."
}

ael.Assumption("plugins_are_pure") {
    title = "Plugins are pure"
    statement = "Plugin functions have no observable side effects on later calls and return the same output for the same arguments."
    description = "Typst does not enforce plugin purity for efficiency reasons; it may cache a call or run it on a different pooled instance."
    if_broken = "Documents produce unpredictable and irreproducible output that depends on cache hits and thread scheduling."
}

ael.Assumption("memoized_inputs_complete") {
    title = "Memoized inputs are complete"
    statement = "Every `#[comemo::memoize]` function reads mutable or environment data only through its hashed arguments and `Tracked` inputs."
    description = "comemo validates a cached result by replaying the tracked calls it recorded; reads through untracked channels (globals, the file system, the clock) are invisible to it. No test proves this property; review guards it."
    if_broken = "`typst watch` and language servers serve stale cached results after an input changes."
}

ael.Assumption("package_cache_intact") {
    title = "Package cache intact"
    statement = "A package version directory that exists in the data or cache directory is complete and untampered."
    description = "`FsPackages::store` makes a fresh download appear atomically, but `obtain` does not check integrity of directories that already exist."
    if_broken = "A partially deleted or edited package keeps failing or compiling wrongly until a user deletes it by hand."
}

# ===================================================================
# Interfaces
# ===================================================================

ael.Interface("compile_api") {
    title = "Compile API"
    mechanism = "api"
    compatibility = "pre-1.0 Rust API: breaking changes ship in 0.x minor releases"
    statement = "`typst::compile::<T: Output>(&dyn World) -> Warned<SourceResult<T>>` for `PagedDocument`, `HtmlDocument`, or `Bundle`, plus `typst::trace` for IDE value tracing."
}

ael.Interface("world_trait") {
    title = "World trait"
    mechanism = "api"
    compatibility = "pre-1.0 Rust API: breaking changes ship in 0.x minor releases"
    statement = "`typst_library::World` (`library`, `book`, `main`, `source`, `file`, `font`, `today`): the only channel through which the compiler reaches files, fonts, and the date."
    description = "`#[comemo::track]`ed, so every call becomes a dependency of the memoized function that made it."
}

ael.Interface("routines_table") {
    title = "Routines table"
    mechanism = "api"
    compatibility = "crate-internal (`#[doc(hidden)]` `LibraryBuilder::from_routines`); every field change requires updating `typst::ROUTINES` in lockstep"
    statement = "`typst_library::routines::Routines`: a static table of function pointers (`rules`, `eval_string`, `eval_closure`, `realize`, `layout_frame`, `html_mathml_body`, `html_span_filled`) through which library code calls into higher crates."
}

ael.Interface("typst_language") {
    title = "Typst language"
    mechanism = "format"
    compatibility = "pre-1.0: breaking language and standard library changes ship only in minor releases"
    statement = "Typst markup, code, and math syntax together with the standard library definitions available in the global scope."
}

ael.Interface("plugin_protocol") {
    title = "Plugin protocol"
    mechanism = "plugin"
    compatibility = "wasm-minimal-protocol, available since Typst 0.8.0; `plugin.transition` since 0.13.0"
    statement = "A plugin exports its `memory` and functions taking n i32 buffer lengths and returning 0 (success) or 1 (UTF-8 error), and imports only `typst_env.wasm_minimal_protocol_write_args_to_buffer` and `typst_env.wasm_minimal_protocol_send_result_to_host`."
}

ael.Interface("pdf_output") {
    title = "PDF output"
    mechanism = "format"
    compatibility = "PDF 1.4 to 2.0 with optional PDF/A and PDF/UA conformance, written through krilla"
    statement = "PDF bytes with optional tagged structure tree, outline, links, attachments, and validated standards conformance."
}

ael.Interface("ide_world") {
    title = "IDE world"
    mechanism = "api"
    compatibility = "pre-1.0 Rust API: breaking changes ship in 0.x minor releases"
    statement = "`typst_ide::IdeWorld: World` adds what IDE analyses need beyond compilation, such as the available package index and file listings."
}

ael.Interface("package_registry") {
    title = "Package registry"
    mechanism = "wire"
    compatibility = "no standardized registry protocol; designed for the official Typst Universe at https://packages.typst.org"
    statement = "Packages download as `{url}/preview/{name}-{version}.tar.gz` gzip tarballs and the version index as `{url}/preview/index.json`."
}

# ===================================================================
# Logical containers
# ===================================================================

ael.Component("compiler") {
    title = "Compiler"
    runtime = "in_process_rust_crates"
    statement = "Environment-agnostic compiler crates: syntax, evaluation, standard library, realization, layout, and the `typst` facade that drives them."
    description = "Pure logical container; its children own the files."
    satisfies = [ref.requirement("typeset_paged_documents"), ref.requirement("incremental_recompilation")]
    forbids = [
        ael.Forbid(ref.component("kit")) { reason = "The compiler reaches files, fonts, and the date only through the World trait; host implementations live in typst-kit.", per = [ref.decision("world_abstraction")] }
        ael.Forbid(ref.component("cli")) { reason = "The CLI is a thin host on top of the compiler; the compiler never depends on its binary." }
        ael.Forbid(ref.component("ide")) { reason = "IDE analyses build on the compiler; a reverse edge would make the compiler depend on its own tooling." }
        ael.Forbid(ref.component("host_services")) { reason = "Network, file watching, and HTTP serving are host concerns; the compiler must stay embeddable in the browser.", per = [ref.decision("world_abstraction"), ref.constraint("wasm32_compiler")] }
        ael.Forbid(ref.component("test_helper")) { reason = "The VS Code test helper is development tooling outside the Rust workspace." }
    ]
}

ael.Component("exporters") {
    title = "Exporters"
    runtime = "in_process_rust_crates"
    statement = "Output crates that turn a layouted `PagedDocument` (or, for HTML, realized content) into PDF, SVG, PNG, HTML, or multi-file bundles."
    description = "Pure logical container; its children own the files."
    forbids = [
        ael.Forbid(ref.component("eval")) { reason = "Exporters never re-enter the interpreter directly; closure calls go through the Routines table.", per = [ref.decision("routines_function_table")] }
        ael.Forbid(ref.component("realize")) { reason = "HTML and bundle export realize content only through the Routines table, keeping exporters independent of the realization crate.", per = [ref.decision("routines_function_table")] }
        ael.Forbid(ref.component("kit")) { reason = "Exporters return bytes; writing them to disk or serving them is the host's job.", per = [ref.decision("world_abstraction")] }
        ael.Forbid(ref.component("cli")) { reason = "The CLI drives exporters; exporters never depend on the binary." }
        ael.Forbid(ref.component("ide")) { reason = "IDE tooling consumes exporters (for jump-to-source), never the reverse." }
        ael.Forbid(ref.component("host_services")) { reason = "Exporters are pure byte producers with no network or file-watch dependencies.", per = [ref.decision("world_abstraction")] }
        ael.Forbid(ref.component("test_helper")) { reason = "The VS Code test helper is development tooling outside the Rust workspace." }
    ]
}

ael.Component("foundation") {
    title = "Foundation crates"
    runtime = "in_process_rust_crates"
    statement = "Leaf crates every other crate builds on: procedural macros, shared utilities, and performance timing."
    description = "Pure logical container; its children own the files."
    forbids = [
        ael.Forbid(ref.component("compiler")) { reason = "Foundation crates sit below the compiler; typst-syntax and typst-library depend on them, so any upward edge is a crate cycle." }
        ael.Forbid(ref.component("exporters")) { reason = "Foundation crates sit below every exporter." }
        ael.Forbid(ref.component("ide")) { reason = "Foundation crates sit below the IDE crate." }
        ael.Forbid(ref.component("kit")) { reason = "Foundation crates sit below host building blocks." }
        ael.Forbid(ref.component("cli")) { reason = "Foundation crates sit below the CLI." }
        ael.Forbid(ref.component("host_services")) { reason = "Foundation crates are shared with the wasm32 compiler and must not pull in host networking.", per = [ref.constraint("wasm32_compiler")] }
    ]
}

# ===================================================================
# The typst facade crate
# ===================================================================

ael.Component("typst") {
    title = "Typst compiler facade"
    parent = ref.component("compiler")
    runtime = "in_process_rust_crate"
    statement = "The `typst` crate: re-exports the library and syntax, drives the introspection loop in `compile`, and wires the concrete implementations into the `Routines` table."
    implements = [ref.interface("compile_api"), ref.interface("routines_table")]
    consumes = [ref.interface("world_trait")]
    satisfies = [ref.requirement("typeset_paged_documents"), ref.requirement("export_html")]
    uses = [
        ael.Use(ref.component("eval")) { purpose = "Evaluates the main source file and fills the `eval_string` and `eval_closure` routine slots." }
        ael.Use(ref.component("realize")) { purpose = "Fills the `realize` routine slot." }
        ael.Use(ref.component("layout")) { purpose = "Registers layout show rules and fills the `layout_frame` routine slot." }
        ael.Use(ref.component("layout_flow")) { purpose = "`typst_layout::layout_frame` is defined in the flow layouter." }
        ael.Use(ref.component("layout_pages")) { purpose = "`PagedDocument::create` drives `layout_document` inside the introspection loop." }
        ael.Use(ref.component("html")) { purpose = "Registers HTML show rules and fills the `html_mathml_body` and `html_span_filled` slots." }
        ael.Use(ref.component("library")) { purpose = "Re-exports the whole standard library and builds `Library` values from the routines table." }
        ael.Use(ref.component("engine")) { purpose = "Constructs `Engine`, `Route`, `Sink`, and `Traced` for each compilation pass." }
        ael.Use(ref.component("foundations")) { purpose = "Uses `Output`, `StyleChain`, and `TargetElem` to drive target-specific compilation." }
        ael.Use(ref.component("introspection")) { purpose = "Feeds the previous iteration's introspector into the next and analyzes non-convergence." }
        ael.Use(ref.component("syntax")) { purpose = "Re-exports `typst::syntax`." }
        ael.Use(ref.component("utils")) { purpose = "Re-exports `typst::utils`; uses `Protected` and `hash128` for diagnostic deduplication." }
        ael.Use(ref.component("timing")) { purpose = "Names each introspection iteration with a `TimingScope`." }
        ael.Use(ref.component("comemo")) { purpose = "Tracks the World and validates introspection constraints between iterations." }
    ]
    forbids = [
        ael.Forbid(ref.component("pdf")) { reason = "Exporters are only dev-dependencies of typst; hosts pass the formats they want to `Library::builder`, so the facade stays exporter-agnostic." }
        ael.Forbid(ref.component("svg")) { reason = "Exporters are only dev-dependencies of typst; hosts pass the formats they want to `Library::builder`." }
        ael.Forbid(ref.component("render")) { reason = "Exporters are only dev-dependencies of typst; hosts pass the formats they want to `Library::builder`." }
        ael.Forbid(ref.component("bundle")) { reason = "typst-bundle depends on typst's output types; the facade only names the Bundle target through `Output`." }
    ]
    preserves = [ref.invariant("introspection_iterations_bounded"), ref.invariant("delayed_errors_promoted_after_final_iteration")]
}

impl.Bind(ref.component("typst")) {
    owns = [impl.glob("crates/typst/**", purpose = "The compiler facade crate: `compile`, `trace`, `LibraryExt`, and `ROUTINES`.")]
    code = [
        impl.file("crates/typst/Cargo.toml", purpose = "Lists exporters only as dev-dependencies.")
        impl.symbol("ROUTINES", purpose = "Static `Routines` table wiring eval, realize, layout, and HTML implementations into the library.")
        impl.symbol("LibraryExt", purpose = "Builds a `Library` from `ROUTINES` and the formats a host registers.")
    ]
}

ael.State(ref.component("typst"), "introspection_loop") {
    title = "Introspection loop"
    form = "model"
    persistence = "memory"
    access = "owner_only"
    concurrency = "single_owner"
    statement = "Per-compilation history of up to `MAX_ITERS - 1` previous documents whose introspectors feed the next layout pass, plus the comemo constraint recorded against the current one."
    phases = ["first_pass", "relayout", "converged", "gave_up"]
    transitions = [
        ael.Transition {
            from = "first_pass"
            to = "converged"
            via = [ref.component("typst").operation("compile")]
            condition = "The document laid out against the empty introspector validates the recorded constraint."
        }
        ael.Transition {
            from = "first_pass"
            to = "relayout"
            via = [ref.component("typst").operation("compile")]
            condition = "Validation fails; the document is pushed to history and the next pass reads its introspector."
        }
        ael.Transition {
            from = "relayout"
            to = "converged"
            via = [ref.component("typst").operation("compile")]
            condition = "The new document's introspector validates the constraint recorded against the previous one."
        }
        ael.Transition {
            from = "relayout"
            to = "gave_up"
            via = [ref.component("typst").operation("compile"), ref.component("introspection").operation("analyze_convergence")]
            condition = "History is full after `MAX_ITERS` passes; recorded introspections are analyzed and non-convergence warnings are added."
        }
    ]
    preserves = [ref.invariant("introspection_iterations_bounded")]
}

impl.Bind(ref.component("typst").state("introspection_loop")) {
    code = [impl.symbol("compile_impl", purpose = "Owns the `ArrayVec` history, the empty introspector for the first pass, and the comemo constraint check that ends the loop.")]
}

ext.PhaseOp(ref.component("typst"), "compile") {
    title = "Compile"
    interface = ref.interface("compile_api")
    phase = "introspect"
    input_repr = "World"
    output_repr = "PagedDocument | HtmlDocument | Bundle"
    world_access = "tracked_world"
    failure_mode = "delayed_until_final_iteration"
    statement = "Evaluates the main source once, then lays the content out repeatedly against the previous pass's introspector until comemo validates the result or `MAX_ITERS` passes run."
    calls = [
        ref.component("eval").operation("eval_source")
        ref.component("layout_pages").operation("layout_document")
        ref.component("html").operation("html_document")
        ref.component("introspection").operation("analyze_convergence")
    ]
    reads = [ref.component("typst").state("introspection_loop")]
    writes = [ref.component("typst").state("introspection_loop")]
    pre = ["The World's library was built through `LibraryExt` so `routines` points at `typst::ROUTINES`."]
    post = [
        "Warnings from the accepted pass (deduplicated by span and message) are returned alongside the output."
        "Delayed errors that remain after the accepted pass are promoted to fatal errors."
        "Fatal errors are deduplicated by span and message before return."
    ]
    errors = {
        HtmlFeatureDisabled = "Compiling the HTML target without the `html` feature fails before evaluation with a hint pointing to issue 5512."
        BundleFeatureDisabled = "Compiling the bundle target without the `bundle` feature fails before evaluation."
        InvalidMainFile = "The main file cannot be read as UTF-8 source; hints suggest a `.typ` sibling when one exists."
        DelayedErrors = "Errors delayed by `Engine::delay` that persist in the final pass are returned as fatal."
    }
    satisfies = [ref.requirement("typeset_paged_documents"), ref.requirement("export_html")]
    preserves = [ref.invariant("introspection_iterations_bounded"), ref.invariant("delayed_errors_promoted_after_final_iteration")]
}

impl.Bind(ref.component("typst").operation("compile")) {
    code = [
        impl.symbol("compile", file = "crates/typst/src/lib.rs", purpose = "Public entry point returning `Warned<SourceResult<T>>`.")
        impl.symbol("compile_impl", purpose = "Evaluates once, relayouts until stable, promotes delayed errors.")
        impl.symbol("warn_or_error_for_html", purpose = "Errors without the `html` feature and warns with it.")
    ]
    verified_by = [impl.symbol("formats", purpose = "Builds libraries with no formats, only HTML, and only a paged format.")]
}

ext.PhaseOp(ref.component("typst"), "trace") {
    title = "Trace values at span"
    interface = ref.interface("compile_api")
    phase = "ide"
    input_repr = "World + Span"
    output_repr = "values and styles observed at the span"
    world_access = "tracked_world"
    failure_mode = "infallible"
    statement = "Runs a full compilation with a `Traced` span and returns up to `Sink::MAX_VALUES` values (with styles) the interpreter observed there, ignoring compile errors."
    calls = [ref.component("eval").operation("eval_source")]
    post = [
        "Only memoized results for the file that contains the traced span are invalidated, because `Traced::get` hides the span from other files."
        "Returns at most 10 values."
    ]
    satisfies = [ref.requirement("ide_services")]
}

impl.Bind(ref.component("typst").operation("trace")) {
    code = [impl.symbol("trace", purpose = "Compiles with a traced span and returns the sink's values.")]
    verified_by = [impl.symbol("test_tooltip_closure", purpose = "IDE tooltip test that depends on traced values for a closure.")]
}

# ===================================================================
# External dependencies
# ===================================================================

ael.Component("comemo") {
    title = "comemo"
    external = True
    statement = "Typst's incremental computation framework: `#[memoize]` caches function results and `Tracked`/`TrackedMut` record the calls a result depended on for later validation."
}

impl.Bind(ref.component("comemo")) {
    packages = ["comemo"]
}

ael.Component("wasmi") {
    title = "wasmi"
    external = True
    statement = "WebAssembly interpreter that runs plugin modules inside the compiler process."
}

impl.Bind(ref.component("wasmi")) {
    packages = ["wasmi"]
}

ael.Component("krilla") {
    title = "krilla"
    external = True
    statement = "PDF writing library that serializes pages, fonts, images, and the tag tree, and validates PDF/A and PDF/UA conformance."
}

impl.Bind(ref.component("krilla")) {
    packages = ["krilla", "krilla_svg"]
}

ael.Component("host_services") {
    title = "Host networking and watching"
    external = True
    statement = "Third-party crates that talk to the network, watch the file system, or serve HTTP: `ureq`, `tiny_http`, `notify`, and OpenSSL bindings."
}

impl.Bind(ref.component("host_services")) {
    packages = ["ureq", "tiny_http", "notify", "openssl", "native_tls"]
}

# ===================================================================
# Language features (in-development, enabled by hosts)
# ===================================================================

ext.LanguageFeature(ref.component("library"), "feature_html") {
    title = "HTML feature"
    feature = "html"
    gates_target = True
    set_at = "boot"
    values = ["off", "on"]
    default = "off"
    statement = "Enables HTML export and the `html` module; without it, compiling the HTML target is an error."
}

ext.LanguageFeature(ref.component("library"), "feature_bundle") {
    title = "Bundle feature"
    feature = "bundle"
    gates_target = True
    set_at = "boot"
    values = ["off", "on"]
    default = "off"
    statement = "Enables multi-file bundle export; without it, compiling the bundle target is an error."
}

ext.LanguageFeature(ref.component("library"), "feature_a11y_extras") {
    title = "Accessibility extras feature"
    feature = "a11y-extras"
    set_at = "boot"
    values = ["off", "on"]
    default = "off"
    statement = "Enables in-development accessibility additions to the standard library."
}

# ===================================================================
# Cross-cutting invariants
# ===================================================================

ext.BoundedRecursion("introspection_iterations_bounded") {
    title = "Introspection iterations bounded"
    category = "liveness"
    limit = 5
    limit_symbol = "MAX_ITERS"
    on_exceed = "warning"
    message = "document did not converge within five attempts"
    statement = "`compile` runs at most `MAX_ITERS` (5) layout passes; if introspections still change, it returns the last document with a non-convergence warning instead of looping."
    description = "When comemo validation fails but no recorded introspection actually changed (a custom introspection filtered the data comemo saw), no warning is issued because the document did converge."
    scope = [ref.component("typst"), ref.component("introspection")]
    bounds = [ael.Bound { measure = ref.measure("introspection_iterations"), op = "<=", limit = 5 }]
}

impl.Bind(ref.invariant("introspection_iterations_bounded")) {
    verified_by = [impl.file("tests/suite/introspection/convergence.typ", purpose = "Non-converging queries, counters, states, and positions warn after five runs and list the observed values; converged-but-not-query cases stay silent.")]
}

ael.Invariant("delayed_errors_promoted_after_final_iteration") {
    title = "Delayed errors wait for the final pass"
    category = "consistency"
    statement = "Errors passed to `Engine::delay` (for example, show rules that fail because the introspector is not ready) are recorded in the sink and become fatal only if they remain in the accepted pass."
    scope = [ref.component("typst"), ref.component("engine")]
}

impl.Bind(ref.invariant("delayed_errors_promoted_after_final_iteration")) {
    verified_by = [impl.file("tests/suite/introspection/convergence.typ", purpose = "`convergence-state-errored` warns about non-convergence instead of failing on an error from an early pass.")]
}

ext.BoundedRecursion("route_nesting_bounded") {
    title = "Route nesting bounded"
    category = "safety"
    limit = 80
    limit_symbol = "Route::MAX_CALL_DEPTH"
    on_exceed = "error"
    message = "maximum function call depth exceeded"
    statement = "Function calls, show rule application, layout nesting, and HTML nesting each fail with a diagnostic once the engine route exceeds 80, 64, 72, and 72 levels respectively, instead of overflowing the stack."
    description = "The show rule limit is the lowest so that interleaved show rule and call recursion always reports the show rule error. The layout and HTML limits have no dedicated suite test."
    scope = [ref.component("engine"), ref.component("eval"), ref.component("realize"), ref.component("layout"), ref.component("html")]
}

impl.Bind(ref.invariant("route_nesting_bounded")) {
    verified_by = [impl.file("tests/suite/scripting/recursion.typ", purpose = "`recursion-maximum-depth` hits the call limit; `recursion-show-math*` hit `maximum show rule depth exceeded`.")]
}

ael.Invariant("world_is_sole_environment") {
    title = "World is the sole environment"
    category = "consistency"
    statement = "Compiler and exporter crates read files, fonts, packages, and the current date only through `World`; no compiler crate opens files, reads the clock, or talks to the network itself."
    description = "Enforced structurally by forbidding `kit`, `cli`, and `host_services` from the compiler and exporters. `std::fs` use outside hosts is limited to `#[cfg(test)]` code."
    scope = [ref.component("compiler"), ref.component("exporters")]
    assumes = [ref.assumption("world_loads_are_cached")]
}

# ===================================================================
# Cross-cutting decisions
# ===================================================================

ael.Decision("four_phase_pipeline") {
    title = "Four-phase pipeline in separate crates"
    statement = "Compilation runs parse -> evaluate -> layout (realize, then lay out) -> export, with each phase in its own crate and the central types in typst-library."
    rationale = "`docs/dev/architecture.md` describes the phases; typst-library docs keep the interwoven type definitions together while splitting behaviour into typst-eval, typst-realize, and typst-layout so each phase can change and compile separately."
    governs = [ref.component("syntax"), ref.component("eval"), ref.component("realize"), ref.component("layout"), ref.component("library"), ref.component("exporters")]
    rejected_alternatives = {
        frames_for_html = "HTML export starts from content instead of frames because layout is the browser's job; exporting positioned frames would lose document semantics."
    }
}

ael.Decision("routines_function_table") {
    title = "Routines function-pointer table"
    statement = "typst-library calls eval, realize, layout, and HTML functions through a static `Routines` table of function pointers that the `typst` crate fills."
    rationale = "Library types (`Content`, `Func`, `Frame`) are needed by every phase crate, but library code such as `Func::call`, `measure`, or bibliography rendering must call back into those phases. The table is \"essentially dynamic linking and done to allow for crate splitting\"."
    governs = [ref.component("library"), ref.component("eval"), ref.component("realize"), ref.component("layout"), ref.component("html"), ref.component("typst")]
    rejected_alternatives = {
        direct_crate_dependencies = "typst-library depending on typst-eval or typst-layout is a crate cycle, because those crates depend on the library's types."
    }
}

ael.Decision("world_abstraction") {
    title = "Environment through World"
    statement = "Files, fonts, packages, and the date reach the compiler only through the `World` trait that each host (CLI, web app, language server, tests) implements."
    rationale = "Typst is deployed in different environments; the World is the one interface the compiler tracks, and it owns caching because it knows when inputs change (fonts can be cached across compilations, sources should be cleared)."
    governs = [ref.component("compiler"), ref.component("exporters"), ref.component("kit"), ref.component("cli")]
    assumes = [ref.assumption("world_loads_are_cached")]
    rejected_alternatives = {
        compiler_side_caching = "The compiler cannot know when a file or font changes, so caching inside it would either go stale or reload too often."
    }
}

ael.Decision("comemo_incremental_compilation") {
    title = "comemo-based incremental compilation"
    statement = "Incrementality comes from memoizing pure functions (module evaluation, closure calls, element layout) whose environment inputs are `Tracked`, rather than from hand-written invalidation."
    rationale = "Typst functions are pure, so a cached result is valid whenever its arguments hash equal and its recorded tracked calls replay to the same answers; this reuses work across `typst watch` iterations and IDE traces automatically."
    governs = [ref.component("eval"), ref.component("layout"), ref.component("library"), ref.component("typst")]
    assumes = [ref.assumption("memoized_inputs_complete")]
    rejected_alternatives = {
        manual_invalidation_graph = "Hand-maintained dependency graphs for every language and layout feature are fragile and miss subtle style or introspection dependencies."
    }
}

ael.Decision("introspection_fixpoint") {
    title = "Introspection by fixpoint iteration"
    statement = "Counters, state, queries, and page numbers are resolved by relayouting against the previous pass's introspector until comemo validation passes, giving up after five passes."
    rationale = "Content can depend on its own layout (tables of contents, page counters); most documents stabilize after one or two passes, and some never do."
    governs = [ref.component("typst"), ref.component("introspection")]
    motivated_by = [ref.invariant("introspection_iterations_bounded")]
    rejected_alternatives = {
        decouple_from_comemo = "Convergence could be checked independently of comemo, but the comemo constraint check is the lighter fast path, so `analyze` runs only after validation has failed."
    }
}

ael.Decision("experimental_targets_gated") {
    title = "Experimental targets behind features"
    statement = "HTML and bundle export compile only when the host enables the matching in-development `Feature`, and always warn that the output may change."
    rationale = "The targets are incomplete; gating prevents documents from silently depending on unstable output."
    governs = [ref.component("typst"), ref.component("html"), ref.component("bundle")]
    rejected_alternatives = {
        ungated_experimental_targets = "Exposing incomplete HTML and bundle export without an explicit opt-in flag would lock in unstable output semantics prematurely."
    }
}

# ===================================================================
# Cross-cutting tradeoffs
# ===================================================================

ael.Tradeoff("fixpoint_convergence_vs_recompile_cost") {
    title = "Introspection fixpoint vs compilation passes"
    statement = "Relayouting up to `MAX_ITERS` (5) times against the previous introspector resolves cyclic layout dependencies at the cost of extra layout passes."
    rationale = "Tables of contents, page numbers, and counters depend on layout results; bounded fixpoint iteration handles them generally while keeping work capped."
    via = [ref.component("typst").operation("compile"), ref.component("introspection").operation("analyze_convergence")]
    sides = [
        ael.TradeoffSide {
            item = ref.requirement("typeset_paged_documents")
            direction = "improves"
            explanation = "Resolves counters, state, page numbers, and bibliographies that depend on final page positions."
        }
        ael.TradeoffSide {
            item = ref.requirement("incremental_recompilation")
            direction = "degrades"
            explanation = "Documents with layout-dependent queries run multiple layout passes before stabilizing."
            measures = [ref.measure("introspection_iterations")]
        }
    ]
}

ael.Tradeoff("value_size_vs_heap_indirection") {
    title = "Compact Value size vs heap allocation"
    statement = "Keeping `Value` at most 32 bytes requires boxing larger variants (`Content`, `Module`, `Array`, `Dict`) behind reference-counted pointers."
    rationale = "Small `Value` copies keep the interpreter fast and 32-bit targets viable, outweighing the indirection on larger composite values."
    via = [ref.component("foundations")]
    sides = [
        ael.TradeoffSide {
            item = ref.invariant("value_size_bounded")
            direction = "improves"
            explanation = "Every expression result stays within 32 bytes on both 64-bit and 32-bit targets."
            measures = [ref.measure("value_size")]
        }
        ael.TradeoffSide {
            item = ref.constraint("ci_32_bit_target")
            direction = "improves"
            explanation = "Compact enum layout avoids bloating stack frames on `i686`."
        }
        ael.TradeoffSide {
            item = ref.requirement("typeset_paged_documents")
            direction = "degrades"
            explanation = "Large values incur heap allocation and reference-count updates when cloned."
        }
    ]
}

ael.Tradeoff("crate_split_vs_routines_indirection") {
    title = "Crate splitting vs Routines function-pointer indirection"
    statement = "Splitting `typst-eval`, `typst-realize`, `typst-layout`, and `typst-html` out of `typst-library` speeds incremental builds at the cost of dynamic dispatch through `Routines`."
    rationale = "Keeping central types in `typst-library` while dispatching phase callbacks through `typst::ROUTINES` breaks crate cycles and shortens rebuild cycles."
    via = [ref.interface("routines_table"), ref.component("typst")]
    sides = [
        ael.TradeoffSide {
            item = ref.constraint("lean_syntax_crate")
            direction = "improves"
            explanation = "Separate crates let syntax, library, and each phase compile independently with minimal dependencies."
        }
        ael.TradeoffSide {
            item = ref.requirement("typeset_paged_documents")
            direction = "degrades"
            explanation = "Cross-phase calls pay function-pointer indirection and require `typst::ROUTINES` to stay wired in lockstep with `Routines`."
        }
    ]
}

ael.Tradeoff("world_delegated_caching_vs_compiler_autonomy") {
    title = "Host-owned World caching vs compiler-managed caching"
    statement = "Leaving file, font, and package caching to host `World` implementations keeps the compiler pure and wasm32-embeddable, at the cost of trusting hosts to cache repeated reads."
    rationale = "Only the host knows when files or fonts can change; compiler-side caching would either go stale or pull OS dependencies into wasm32 builds."
    via = [ref.interface("world_trait"), ref.component("kit")]
    assumes = [ref.assumption("world_loads_are_cached")]
    sides = [
        ael.TradeoffSide {
            item = ref.constraint("wasm32_compiler")
            direction = "improves"
            explanation = "Compiler crates carry zero filesystem or network dependencies and build cleanly for browsers."
        }
        ael.TradeoffSide {
            item = ref.requirement("incremental_recompilation")
            direction = "degrades"
            explanation = "Uncached `World` implementations slow down comemo replay validation on every recompile."
        }
    ]
}

# ===================================================================
# Cross-cutting flows
# ===================================================================

ael.Flow("compile_to_file") {
    title = "Compile to file"
    mode = "pipeline"
    trigger = ref.component("cli").operation("compile_command")
    statement = "The CLI builds a SystemWorld, compiles the main file to a document through the introspection loop, exports it, and writes the bytes."
    steps = [
        ael.Step(ref.component("cli").operation("compile_command")) { action = "Parses arguments, builds the SystemWorld with fonts, packages, inputs, and features." }
        ael.Step(ref.component("typst").operation("compile")) { action = "Evaluates the main file and relayouts until introspection converges." }
        ael.Step(ref.component("eval").operation("eval_source")) { action = "Evaluates the main source (memoized) into a module whose content is laid out." }
        ael.Step(ref.flow("introspection_fixpoint")) { action = "Lays the content out until it stabilizes or five passes run." }
        ael.Step(ref.component("pdf").operation("export_pdf")) { action = "Converts the paged document into PDF bytes (or SVG, PNG, HTML for other formats)." }
    ]
    satisfies = [ref.requirement("cli_workflows"), ref.requirement("typeset_paged_documents")]
    preserves = [ref.invariant("delayed_errors_promoted_after_final_iteration")]
}

ael.Flow("introspection_fixpoint") {
    title = "Introspection fixpoint"
    mode = "loop"
    trigger = ref.component("typst").operation("compile")
    watches = [ref.component("typst").state("introspection_loop")]
    statement = "Each pass lays the evaluated content out against the previous pass's introspector; the loop ends when comemo validates the new introspector or after five passes."
    steps = [
        ael.Step(ref.component("layout_pages").operation("layout_document")) { action = "Realizes root content and lays out pages, recording introspections in a fresh sink." }
        ael.Step(ref.component("typst").operation("compile")) { action = "Validates the comemo constraint against the new document's introspector." }
        ael.Step(ref.component("introspection").operation("analyze_convergence")) { action = "After the fifth pass, diagnoses which introspections kept changing." }
    ]
    preserves = [ref.invariant("introspection_iterations_bounded"), ref.invariant("delayed_errors_promoted_after_final_iteration")]
}

ael.Flow("show_rule_application") {
    title = "Show rule application"
    mode = "pipeline"
    trigger = ref.component("realize").operation("realize")
    statement = "Realization applies show rules recursively; user show rules are closures that the library calls back into the interpreter through the Routines table."
    steps = [
        ael.Step(ref.component("realize").operation("realize")) { action = "Visits content, finds the highest-priority matching recipe, and checks the show rule depth." }
        ael.Step(ref.component("foundations").operation("call_func")) { action = "Calls the recipe's function with the matched element." }
        ael.Step(ref.component("eval").operation("eval_closure")) { action = "Evaluates the closure body (memoized on captures and arguments) and returns content that is realized again." }
    ]
    preserves = [ref.invariant("route_nesting_bounded")]
}

ael.Flow("incremental_edit") {
    title = "Incremental edit and recompile"
    mode = "pipeline"
    trigger = ref.component("syntax").operation("edit_source")
    statement = "A host edits a source in place, the parser reparses only the affected region, and the next compilation reuses memoized results whose tracked inputs are unchanged."
    steps = [
        ael.Step(ref.component("syntax").operation("edit_source")) { action = "Replaces a byte range and reparses the smallest enclosing markup or block, renumbering spans locally." }
        ael.Step(ref.component("kit").operation("load_file")) { action = "On recompilation, the FileStore serves the edited source and reloads only stale slots." }
        ael.Step(ref.component("typst").operation("compile")) { action = "Recompiles; comemo replays tracked calls and reuses unaffected evaluation and layout results." }
    ]
    satisfies = [ref.requirement("incremental_recompilation")]
    preserves = [ref.invariant("reparse_equals_full_parse"), ref.invariant("span_numbers_ordered")]
}

ael.Flow("package_import") {
    title = "Package import"
    mode = "pipeline"
    trigger = ref.component("eval").operation("import_module")
    statement = "An `@namespace/name:version` import resolves through the World to a package root, downloading and caching `preview` packages on first use."
    steps = [
        ael.Step(ref.component("eval").operation("import_module")) { action = "Parses the package spec, loads `typst.toml` and the entrypoint through World, and rejects cyclic imports." }
        ael.Step(ref.component("kit").operation("obtain_package")) { action = "Serves the package from the data directory or cache, else downloads the `preview` tarball." }
        ael.Step(ref.component("kit").operation("store_package")) { action = "Unpacks into a sibling temp directory and atomically renames it into the cache." }
    ]
    satisfies = [ref.requirement("package_imports")]
    preserves = [ref.invariant("cyclic_imports_rejected"), ref.invariant("package_store_atomic")]
}
