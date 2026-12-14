# typst-library: the standard library and the compiler's central types; engine context, foundations, and introspection.

import ael
import ael.impl
import ael.ref
import ext

ael.Component("library") {
    title = "Standard library"
    parent = ref.component("compiler")
    runtime = "in_process_rust_crate"
    statement = "Typst's standard library and every central compiler type (`Value`, `Content`, `Styles`, `Frame`, `World`, `Engine`), assembled into a `Library` from the formats a host registers."
    description = "Most compilation behaviour lives in typst-eval, typst-realize, and typst-layout; the library reaches them only through the `Routines` table stored in `Library`."
    implements = [ref.interface("world_trait"), ref.interface("typst_language")]
    consumes = [ref.interface("routines_table")]
    uses = [
        ref.component("engine")
        ref.component("foundations")
        ref.component("introspection")
        ref.component("layout_model")
        ref.component("loading")
        ref.component("model")
        ref.component("visualize")
        ref.component("math_model")
        ref.component("text")
        ael.Use(ref.component("syntax")) { purpose = "Uses `FileId`, `Source`, and spans in the World trait and diagnostics." }
        ael.Use(ref.component("utils")) { purpose = "Uses `LazyHash` and `SmallBitSet` for the library and feature set." }
        ael.Use(ref.component("macros")) { purpose = "Defines elements, functions, types, and casts with the procedural macros." }
        ael.Use(ref.component("comemo")) { purpose = "Tracks `World`, `Introspector`, `Sink`, `Route`, and `Context`; memoizes expensive library functions." }
    ]
    forbids = [
        ael.Forbid(ref.component("eval")) { reason = "Library code calls closures and evaluates strings only through `Routines::eval_closure` and `Routines::eval_string`.", per = [ref.decision("routines_function_table")] }
        ael.Forbid(ref.component("realize")) { reason = "Library code realizes content only through `Routines::realize`.", per = [ref.decision("routines_function_table")] }
        ael.Forbid(ref.component("layout")) { reason = "Library code (e.g. `measure`, tilings) lays out content only through `Routines::layout_frame`; typst-layout depends on the library's types.", per = [ref.decision("routines_function_table")] }
        ael.Forbid(ref.component("typst")) { reason = "The facade fully re-exports the library; a reverse edge is a crate cycle." }
        ael.Forbid(ref.component("exporters")) { reason = "Exporters depend on library types and register their formats at `Library::builder`; the library never names an exporter.", per = [ref.decision("four_phase_pipeline")] }
    ]
}

impl.Bind(ref.component("library")) {
    owns = [impl.glob("crates/typst-library/**", purpose = "Standard library crate root, format registry, and symbol definitions; submodules are owned by child components.")]
    code = [
        impl.symbol("World", purpose = "The tracked environment trait: library, font book, main file, sources, files, fonts, and today.")
        impl.symbol("Library", purpose = "Global and math modules, default styles, native rules, features, formats, and the `routines` table.")
        impl.symbol("LibraryBuilder::build", file = "crates/typst-library/src/lib.rs", purpose = "Builds the global scope and collects native show rules from `routines.rules` and each registered format.")
        impl.symbol("Feature", purpose = "In-development features: `html`, `bundle`, `a11y-extras`.")
    ]
}

impl.Bind(ref.component("library").config("feature_html")) {
    code = [impl.symbol("Features::is_enabled", file = "crates/typst-library/src/lib.rs", purpose = "Checks whether a host enabled an in-development feature.")]
}

impl.Bind(ref.component("library").config("feature_bundle")) {
    code = [impl.symbol("Feature", file = "crates/typst-library/src/lib.rs", purpose = "Defines `Feature::Bundle` gated at library construction.")]
}

impl.Bind(ref.component("library").config("feature_a11y_extras")) {
    code = [impl.symbol("Feature", file = "crates/typst-library/src/lib.rs", purpose = "Defines `Feature::A11yExtras` gated at library construction.")]
}

# ===================================================================
# engine: compilation context, route, sink, diagnostics, routines
# ===================================================================

ael.Component("engine") {
    title = "Engine context"
    parent = ref.component("library")
    runtime = "in_process_rust_crate"
    statement = "The `Engine` threaded through every phase (tracked World, library, protected introspector, traced span, sink, route), the `Routines` table definition, and diagnostics."
    implements = [ref.interface("routines_table")]
    uses = [
        ref.component("library")
        ref.component("foundations")
        ref.component("introspection")
        ref.component("layout_model")
        ref.component("loading")
        ref.component("model")
        ref.component("visualize")
        ael.Use(ref.component("syntax")) { purpose = "Spans and file ids in diagnostics and routes." }
        ael.Use(ref.component("utils")) { purpose = "`Protected` wraps the introspector; `hash128` deduplicates warnings." }
        ael.Use(ref.component("comemo")) { purpose = "`Sink`, `Route`, and `Traced` are `#[comemo::track]`ed." }
    ]
    preserves = [ref.invariant("route_nesting_bounded"), ref.invariant("delayed_errors_promoted_after_final_iteration")]
}

impl.Bind(ref.component("engine")) {
    owns = [
        impl.glob("crates/typst-library/src/engine.rs", purpose = "Engine, Route, Sink, and Traced.")
        impl.glob("crates/typst-library/src/routines.rs", purpose = "The `Routines` function-pointer table and the types its signatures need.")
        impl.glob("crates/typst-library/src/diag.rs", purpose = "Source diagnostics, hints, tracepoints, and result helpers.")
    ]
    code = [
        impl.symbol("Engine", purpose = "Holds everything a phase needs during compilation.")
        impl.file("crates/typst-library/src/routines.rs", purpose = "`routines!` macro defining the `Routines` table of function pointers.")
    ]
}

ael.State(ref.component("engine"), "sink") {
    title = "Sink"
    form = "log"
    persistence = "memory"
    access = "shared_write"
    concurrency = "append_only"
    statement = "Push-only record of introspections, delayed errors, deduplicated warnings, and up to 10 traced values for one compilation pass."
    description = "All tracked methods have the form `(&mut self, ..) -> ()`; `Engine::parallelize` gives each task its own sink and merges them in input order."
    preserves = [ref.invariant("delayed_errors_promoted_after_final_iteration")]
}

impl.Bind(ref.component("engine").state("sink")) {
    code = [
        impl.symbol("Sink", purpose = "Introspections, delayed errors, warnings with a dedup hash set, and traced values.")
        impl.symbol("Sink::warn", file = "crates/typst-library/src/engine.rs", purpose = "Drops a warning whose span and message hash was already recorded.")
    ]
}

ael.State(ref.component("engine"), "route") {
    title = "Route"
    form = "model"
    persistence = "memory"
    access = "shared_write"
    concurrency = "atomic"
    statement = "Linked chain of route segments recording which files are being evaluated and how deep calls, show rules, and layouts are nested."
    description = "Each segment caches an upper bound on its parent chain length in a relaxed `AtomicUsize`, so depth checks stay cheap without defeating cache reuse at different depths."
    preserves = [ref.invariant("route_nesting_bounded"), ref.invariant("cyclic_imports_rejected")]
}

impl.Bind(ref.component("engine").state("route")) {
    code = [
        impl.symbol("Route", purpose = "Route segment with outer link, file id, length, and cached upper bound.")
        impl.symbol("Route::within", file = "crates/typst-library/src/engine.rs", purpose = "Tracked depth check that tightens the cached upper bound with compare-exchange.")
        impl.symbol("Route::contains", file = "crates/typst-library/src/engine.rs", purpose = "Tracked check whether a file is already being evaluated.")
    ]
}

ael.Operation(ref.component("engine"), "check_nesting") {
    title = "Check nesting depth"
    statement = "Fails with a hinted error when the route exceeds the show rule (64), layout (72), HTML (72), or call (80) depth."
    reads = [ref.component("engine").state("route")]
    effects = {forbids = ["io", "blocking"]}
    post = ["Returns `Ok` while the route is within the limit; the lower show rule limit takes precedence when checks interleave."]
    errors = {
        MaxShowRuleDepth = "`maximum show rule depth exceeded` with hints that a show rule may match its own output."
        MaxLayoutDepth = "`maximum layout depth exceeded`."
        MaxHtmlDepth = "`maximum HTML depth exceeded`."
        MaxCallDepth = "`maximum function call depth exceeded`."
    }
    preserves = [ref.invariant("route_nesting_bounded")]
}

impl.Bind(ref.component("engine").operation("check_nesting")) {
    code = [
        impl.symbol("Route::check_show_depth", file = "crates/typst-library/src/engine.rs", purpose = "Show rule depth check called by realization.")
        impl.symbol("Route::check_call_depth", file = "crates/typst-library/src/engine.rs", purpose = "Call depth check called by the interpreter.")
        impl.symbol("Route::check_layout_depth", file = "crates/typst-library/src/engine.rs", purpose = "Layout depth check called by the flow layouter.")
        impl.symbol("Route::check_html_depth", file = "crates/typst-library/src/engine.rs", purpose = "HTML depth check called by HTML fragment conversion.")
    ]
}

ael.Operation(ref.component("engine"), "delay_error") {
    title = "Delay error"
    statement = "Turns a failed result into a default value and records the errors as delayed in the sink, so early introspection passes can proceed."
    writes = [ref.component("engine").state("sink")]
    post = ["Returns `T::default()` on error; the errors become fatal only if they recur in the accepted pass."]
    preserves = [ref.invariant("delayed_errors_promoted_after_final_iteration")]
}

impl.Bind(ref.component("engine").operation("delay_error")) {
    code = [impl.symbol("Engine::delay", file = "crates/typst-library/src/engine.rs", purpose = "Records errors as delayed and returns a default.")]
}

ael.Operation(ref.component("engine"), "parallelize") {
    title = "Parallelize"
    statement = "Runs closures over items in parallel on rayon, each with its own engine and sink, then merges the sinks into the caller's in input order."
    writes = [ref.component("engine").state("sink")]
    post = [
        "Outputs are yielded in input order."
        "Warnings from sub-sinks pass through `Sink::warn` again, so duplicates across tasks are dropped."
    ]
}

impl.Bind(ref.component("engine").operation("parallelize")) {
    code = [impl.symbol("Engine::parallelize", file = "crates/typst-library/src/engine.rs", purpose = "Collects into a vector and uses `into_par_iter` because `par_bridge` does not keep order.")]
}

# ===================================================================
# foundations: values, content, styles, functions, plugins
# ===================================================================

ael.Component("foundations") {
    title = "Foundations"
    parent = ref.component("library")
    runtime = "in_process_rust_crate"
    statement = "Dynamic values, content and elements, styles and recipes, functions, scopes, modules, selectors, and the WebAssembly plugin runtime."
    implements = [ref.interface("plugin_protocol")]
    uses = [
        ref.component("library")
        ref.component("engine")
        ref.component("introspection")
        ref.component("layout_model")
        ref.component("text")
        ref.component("visualize")
        ref.component("model")
        ref.component("loading")
        ref.component("math_model")
        ael.Use(ref.component("syntax")) { purpose = "Spans, AST nodes for closures, and file paths." }
        ael.Use(ref.component("utils")) { purpose = "Hashing, `LazyHash`, and small collections." }
        ael.Use(ref.component("macros")) { purpose = "Defines foundational types and functions." }
        ael.Use(ref.component("wasmi")) { purpose = "Instantiates and runs plugin modules." }
        ael.Use(ref.component("comemo")) { purpose = "Memoizes plugin loading and calls; tracks `Context`." }
    ]
    satisfies = [ref.requirement("wasm_plugins")]
    preserves = [ref.invariant("plugin_sandboxed"), ref.invariant("content_raw_memory_safe"), ref.invariant("value_size_bounded")]
}

impl.Bind(ref.component("foundations")) {
    owns = [impl.glob("crates/typst-library/src/foundations/**", purpose = "Values, content, styles, functions, scopes, modules, and plugins.")]
    code = [
        impl.symbol("Value", purpose = "The dynamic value enum produced by every expression.")
        impl.symbol("Content", purpose = "Reference-counted, type-erased element tree with styles and location.")
        impl.symbol("StyleChain", purpose = "Linked chain of style lists that resolves properties for realization and layout.")
    ]
}

ael.State(ref.component("foundations"), "plugin_instance_pool") {
    title = "Plugin instance pool"
    form = "pool"
    persistence = "memory"
    access = "owner_only"
    concurrency = "mutex"
    statement = "Per-plugin `Mutex<Vec<PluginInstance>>` of wasmi instances plus an optional memory snapshot that new instances restore after a transition."
    phases = ["pooled", "in_call", "discarded"]
    transitions = [
        ael.Transition {
            from = "pooled"
            to = "in_call"
            via = [ref.component("foundations").operation("call_plugin"), ref.component("foundations").operation("transition_plugin")]
            condition = "`acquire` pops an instance, or instantiates a new one (restoring the snapshot) when the pool is empty."
        }
        ael.Transition {
            from = "in_call"
            to = "pooled"
            via = [ref.component("foundations").operation("call_plugin")]
            condition = "The call succeeded; the instance is pushed back for reuse."
        }
        ael.Transition {
            from = "in_call"
            to = "discarded"
            via = [ref.component("foundations").operation("call_plugin"), ref.component("foundations").operation("transition_plugin")]
            condition = "The call failed (trap, protocol violation, error code); the instance may be damaged and is dropped instead of returned."
        }
    ]
    preserves = [ref.invariant("plugin_sandboxed")]
}

impl.Bind(ref.component("foundations").state("plugin_instance_pool")) {
    code = [
        impl.symbol("Plugin", purpose = "Shared base module, instance pool, transition snapshot, and fingerprint.")
        impl.symbol("Plugin::acquire", file = "crates/typst-library/src/foundations/plugin.rs", purpose = "Pops a pooled instance after releasing the lock, or creates a new one.")
    ]
}

ael.Operation(ref.component("foundations"), "call_func") {
    title = "Call function"
    statement = "Calls a native function, element constructor, user closure, plugin function, or partially applied function with arguments in a tracked context."
    description = "Closures go through `routines.eval_closure`, the library's only path into the interpreter."
    calls = [ref.component("foundations").operation("call_plugin")]
    post = [
        "Errors are annotated with a call tracepoint at the call span."
        "Unconsumed arguments are an error for native, element, and plugin functions."
    ]
    errors = {
        UnexpectedArgument = "Arguments left after the callee consumed its parameters."
        CastError = "The returned value cannot be cast to the expected Rust type."
    }
}

impl.Bind(ref.component("foundations").operation("call_func")) {
    code = [impl.symbol("Func::call", file = "crates/typst-library/src/foundations/func.rs", purpose = "Typed call entry that dispatches through `call_impl`.")]
    verified_by = [impl.file("tests/suite/scripting/call.typ", purpose = "Function calls, argument errors, and method calls.")]
}

ael.Operation(ref.component("foundations"), "call_plugin") {
    title = "Call plugin function"
    interface = ref.interface("plugin_protocol")
    statement = "Calls an exported WebAssembly function with byte-buffer arguments on a pooled instance and returns its result bytes."
    reads = [ref.component("foundations").state("plugin_instance_pool")]
    writes = [ref.component("foundations").state("plugin_instance_pool")]
    effects = ["allocates"]
    pre = ["The plugin function is pure; impure functions must be called through `plugin.transition`."]
    post = [
        "The result is memoized on the plugin fingerprint, function name, and arguments."
        "The instance returns to the pool only after a successful call."
    ]
    errors = {
        PluginError = "The function returned 1; the buffer it sent is reported as a UTF-8 error message."
        PluginPanic = "The module trapped (panic, out-of-bounds memory access); the instance is discarded."
        ProtocolViolation = "Wrong argument count or out-of-bounds reads or writes through the protocol imports."
    }
    preserves = [ref.invariant("plugin_sandboxed")]
}

impl.Bind(ref.component("foundations").operation("call_plugin")) {
    code = [
        impl.symbol("PluginFunc::call", file = "crates/typst-library/src/foundations/plugin.rs", purpose = "`#[comemo::memoize]` plugin call.")
        impl.symbol("Plugin::call", file = "crates/typst-library/src/foundations/plugin.rs", purpose = "Acquires an instance, calls, and returns it to the pool only on success.")
        impl.symbol("Plugin::new", file = "crates/typst-library/src/foundations/plugin.rs", purpose = "Disables relaxed SIMD, requires an exported memory, and links only the two `typst_env` imports.")
    ]
    verified_by = [impl.file("tests/suite/foundations/plugin.typ", purpose = "Basic calls, wrong argument counts and types, plugin errors, panics, and out-of-bounds reads and writes.")]
}

ael.Operation(ref.component("foundations"), "transition_plugin") {
    title = "Transition plugin"
    interface = ref.interface("plugin_protocol")
    statement = "Runs a mutating plugin call and returns a derived plugin module whose instances observe the mutation, leaving the original plugin untouched."
    reads = [ref.component("foundations").state("plugin_instance_pool")]
    writes = [ref.component("foundations").state("plugin_instance_pool")]
    effects = ["allocates"]
    post = [
        "The mutated instance moves into the derived plugin, whose snapshot seeds its future instances."
        "The derived plugin's fingerprint hashes the previous fingerprint, function name, and arguments, so siblings compare unequal."
        "Only changes to linear memory are guaranteed to carry over, not changes to WebAssembly globals."
    ]
    errors = {
        PluginError = "The mutating call failed; no derived plugin is created and the instance is discarded."
    }
    preserves = [ref.invariant("plugin_sandboxed")]
}

impl.Bind(ref.component("foundations").operation("transition_plugin")) {
    code = [
        impl.symbol("PluginFunc::transition", file = "crates/typst-library/src/foundations/plugin.rs", purpose = "`#[comemo::memoize]` transition entry point.")
        impl.symbol("Plugin::transition", file = "crates/typst-library/src/foundations/plugin.rs", purpose = "Moves the mutated instance and snapshot into a new plugin.")
    ]
    verified_by = [impl.file("tests/suite/foundations/plugin.typ", purpose = "`plugin-transition` checks the base plugin is unaffected while the derived one sees the mutation.")]
}

ael.Invariant("plugin_sandboxed") {
    title = "Plugins are sandboxed and deterministic"
    category = "security"
    statement = "Plugins run in wasmi with only the two `typst_env` protocol imports linked (no WASI, no host I/O), relaxed SIMD disabled, and failed instances never reused."
    description = "A plugin cannot read files, the clock, or the network; it sees only the byte buffers Typst passes in."
    scope = [ref.component("foundations")]
    assumes = [ref.assumption("plugins_are_pure")]
}

impl.Bind(ref.invariant("plugin_sandboxed")) {
    verified_by = [impl.file("tests/suite/foundations/plugin.typ", purpose = "Out-of-bounds reads and writes and panics are contained as errors.")]
}

ael.Invariant("content_raw_memory_safe") {
    title = "Raw content storage is memory-safe"
    category = "safety"
    statement = "The unsafe type-erased storage behind `Content` (header, element payload, and vtable) is free of undefined behavior for creation, cloning, field access, and drop."
    scope = [ref.component("foundations")]
}

impl.Bind(ref.invariant("content_raw_memory_safe")) {
    verified_by = [impl.symbol("test_miri", purpose = "Exercises raw content operations; CI runs it under Miri.")]
}

ael.Invariant("value_size_bounded") {
    title = "Value fits in 32 bytes"
    category = "budget"
    statement = "`Value` stays at most 32 bytes so the interpreter can move values cheaply."
    scope = [ref.component("foundations")]
    bounds = [ael.Bound { measure = ref.measure("value_size"), op = "<=", limit = 32 }]
}

impl.Bind(ref.invariant("value_size_bounded")) {
    verified_by = [impl.symbol("test_value_size", purpose = "Asserts `size_of::<Value>() <= 32`.")]
}

ael.Decision("plugin_transition_api") {
    title = "Mutation only through plugin transitions"
    statement = "Mutating plugin calls go through `plugin.transition`, which returns a new module and leaves the original unaffected; ordinary calls must be pure."
    rationale = "Typst functions must be pure: results may be cached and calls may run on different instances in parallel, so mutation must create a new, distinctly hashed value."
    governs = [ref.component("foundations")]
    assumes = [ref.assumption("plugins_are_pure")]
    rejected_alternatives = {
        impure_direct_calls = "Calling a mutating function directly gives results that depend on cache hits and on which pooled instance ran, so output becomes irreproducible."
    }
}

# ===================================================================
# introspection: locations, counters, state, queries, convergence
# ===================================================================

ael.Component("introspection") {
    title = "Introspection"
    parent = ref.component("library")
    runtime = "in_process_rust_crate"
    statement = "Locations, locators, tags, counters, state, queries, and the `Introspector` interface through which content observes the previous layout pass; diagnoses non-convergence."
    uses = [
        ref.component("foundations")
        ref.component("library")
        ref.component("engine")
        ref.component("layout_model")
        ref.component("model")
        ref.component("math_model")
        ael.Use(ref.component("syntax")) { purpose = "Spans for non-convergence diagnostics." }
        ael.Use(ref.component("utils")) { purpose = "Hashing and `Protected`." }
        ael.Use(ref.component("macros")) { purpose = "Defines introspection elements and functions." }
        ael.Use(ref.component("comemo")) { purpose = "`Introspector` is tracked; counter and state sequences are memoized." }
    ]
    preserves = [ref.invariant("introspection_iterations_bounded")]
}

impl.Bind(ref.component("introspection")) {
    owns = [impl.glob("crates/typst-library/src/introspection/**", purpose = "Introspector, locator, counters, state, queries, and convergence analysis.")]
    code = [
        impl.symbol("Introspector", purpose = "Tracked trait for querying elements, positions, and pages of the previous pass.")
        impl.symbol("MAX_ITERS", purpose = "Iteration limit (5) of the introspection loop.")
    ]
}

ext.PhaseOp(ref.component("introspection"), "analyze_convergence") {
    title = "Analyze convergence"
    phase = "introspect"
    input_repr = "introspectors of every pass + recorded introspections"
    output_repr = "non-convergence warnings"
    world_access = "tracked_world"
    failure_mode = "infallible"
    statement = "After the last allowed pass, asks each recorded introspection whether its output changed across passes and emits a summary warning plus one detailed warning per unstable introspection."
    post = [
        "Emits nothing when no recorded introspection changed, even though comemo validation failed."
        "The summary warning hints at the number of detailed warnings and links to the convergence help page."
    ]
    preserves = [ref.invariant("introspection_iterations_bounded")]
}

impl.Bind(ref.component("introspection").operation("analyze_convergence")) {
    code = [impl.symbol("analyze", file = "crates/typst-library/src/introspection/convergence.rs", purpose = "Collects per-introspection diagnoses and prepends the summary warning.")]
    verified_by = [impl.file("tests/suite/introspection/convergence.typ", purpose = "Expected warnings and hints for queries, counters, state, positions, and bibliography.")]
}
