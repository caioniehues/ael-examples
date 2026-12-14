# typst-eval: the tree-walking interpreter that turns sources into modules of content and bindings.

import ael
import ael.impl
import ael.ref
import ext

ael.Component("eval") {
    title = "Interpreter"
    parent = ref.component("compiler")
    runtime = "in_process_rust_crate"
    statement = "Tree-walking interpreter: evaluates a parsed `Source` into a `Module` (content plus a scope of bindings), calls closures, evaluates strings, and resolves imports."
    description = "Closures capture the values of free variables at definition time, so a closure call is a pure function of its syntax, captures, and arguments and can be memoized across module re-evaluations."
    implements = [ref.interface("routines_table")]
    consumes = [ref.interface("world_trait")]
    uses = [
        ael.Use(ref.component("syntax")) { purpose = "Evaluates the typed AST view of the parsed tree; parses strings for `eval`." }
        ael.Use(ref.component("library")) { purpose = "Uses `World` and `Library`." }
        ael.Use(ref.component("engine")) { purpose = "Checks call depth on `Route`, records traces/warnings in `Sink`, and emits `SourceDiagnostic`s." }
        ael.Use(ref.component("foundations")) { purpose = "Produces `Value`, `Content`, `Func`, `Scope`, `Styles`, and `Module`." }
        ael.Use(ref.component("introspection")) { purpose = "Evaluates strings and closures against a tracked introspector." }
        ael.Use(ref.component("math_model")) { purpose = "Builds `EquationElem` and math elements from math syntax." }
        ael.Use(ref.component("model")) { purpose = "Builds markup elements such as headings, lists, and references." }
        ael.Use(ref.component("text")) { purpose = "Builds text, space, and smart quote elements from markup." }
        ael.Use(ref.component("layout_model")) { purpose = "Recognizes layout elements in `set` rule targets." }
        ael.Use(ref.component("utils")) { purpose = "Uses `LazyHash`, `Protected`, and small helpers." }
        ael.Use(ref.component("comemo")) { purpose = "Memoizes module evaluation, string evaluation, and closure calls." }
    ]
    forbids = [
        ael.Forbid(ref.component("realize")) { reason = "Evaluation produces content; show rules are applied later by realization, which calls back into eval only through Routines.", per = [ref.decision("routines_function_table")] }
        ael.Forbid(ref.component("layout")) { reason = "Evaluation is target-agnostic and runs once per compilation, before the layout loop.", per = [ref.decision("four_phase_pipeline")] }
        ael.Forbid(ref.component("typst")) { reason = "The facade calls `typst_eval::eval`; a reverse edge is a crate cycle." }
    ]
    preserves = [ref.invariant("cyclic_imports_rejected"), ref.invariant("route_nesting_bounded")]
}

impl.Bind(ref.component("eval")) {
    owns = [impl.glob("crates/typst-eval/**", purpose = "Interpreter: VM, expression evaluation, calls and captures, imports, rules, and operators.")]
    code = [
        impl.symbol("Eval", purpose = "Trait implemented by every AST node: `fn eval(&self, vm: &mut Vm) -> SourceResult<Output>`.")
        impl.symbol("CapturesVisitor", purpose = "Finds free variables in a closure body so their values can be captured.")
    ]
}

ext.PhaseOp(ref.component("eval"), "eval_source") {
    title = "Evaluate source"
    phase = "eval"
    input_repr = "Source"
    output_repr = "Module"
    memoized = True
    tracked_inputs = ["world", "traced", "sink", "route", "library"]
    world_access = "tracked_world"
    failure_mode = "source_diagnostics"
    statement = "Evaluates a source file into a module, against an empty introspector so module evaluation never depends on layout."
    pre = ["The source's file id is not already on the route (callers check for cyclic imports)."]
    post = [
        "Returns the module's content and top-level scope, named after the file stem."
        "Syntax errors abort evaluation with those errors unless a span is being traced for the IDE; syntax warnings go to the sink."
        "A stray `break`, `continue`, or `return` at the top level is an error."
    ]
    errors = {
        SyntaxErrors = "Errors embedded in the tree are returned without evaluating."
        CyclicEvaluation = "Panics if the file is already on the route; `import_module` turns cycles into `cyclic import` errors before reaching this point."
    }
}

impl.Bind(ref.component("eval").operation("eval_source")) {
    code = [impl.symbol("eval", file = "crates/typst-eval/src/lib.rs", purpose = "`#[comemo::memoize]` module evaluation with an empty introspector.")]
    verified_by = [impl.file("tests/suite/scripting/module.typ", purpose = "Module evaluation, scoping, and top-level control flow errors.")]
}

ext.RoutineOp(ref.component("eval"), "eval_closure") {
    title = "Evaluate closure"
    interface = ref.interface("routines_table")
    routine = "eval_closure"
    implemented_in = "typst-eval"
    called_from = ["typst-library"]
    statement = "Calls a user closure in a fresh VM whose scope starts from the closure's captured values, with defaults and arguments bound to its parameters."
    pre = ["The call site has already checked the function call depth on the route."]
    post = [
        "The result depends only on the closure's syntax, captures, arguments, context, and tracked inputs, so it is memoized across module re-evaluations."
        "A named closure can refer to itself for recursion."
    ]
    errors = {
        ArgumentMismatch = "Missing or unexpected arguments are reported at the call span."
        ForbiddenFlow = "`break` or `continue` escaping the closure body is an error."
    }
    preserves = [ref.invariant("route_nesting_bounded")]
}

impl.Bind(ref.component("eval").operation("eval_closure")) {
    code = [impl.symbol("eval_closure", purpose = "`#[comemo::memoize]` closure call starting from `closure.captured`.")]
    verified_by = [
        impl.symbol("test_captures", purpose = "Checks which variables the captures visitor collects.")
        impl.file("tests/suite/scripting/closure.typ", purpose = "Closure capture, defaults, and argument binding.")
    ]
}

ext.RoutineOp(ref.component("eval"), "eval_string") {
    title = "Evaluate string"
    interface = ref.interface("routines_table")
    routine = "eval_string"
    implemented_in = "typst-eval"
    called_from = ["typst-library"]
    statement = "Parses and evaluates a string as code, markup, or math (for the `eval` function and raw block rendering) with spans either uniform or mapped into a real file."
    pre = ["With `SpanMode::Mapped`, the range mapper describes how the evaluated text maps into the file it came from."]
    post = [
        "Diagnostics point at the call site (uniform spans) or at the precise location in the mapped file."
        "Syntax errors abort before evaluation; syntax warnings go to the sink."
    ]
    errors = {
        SyntaxErrors = "Errors in the parsed string are returned without evaluating."
        MapperError = "A range that the mapper cannot map is reported at `mapper_error_span`."
    }
}

impl.Bind(ref.component("eval").operation("eval_string")) {
    code = [impl.symbol("eval_string", purpose = "`#[comemo::memoize]` string evaluation in code, markup, or math mode.")]
    verified_by = [impl.file("tests/suite/foundations/eval.typ", purpose = "The `eval` function in each syntax mode, with scopes and error spans.")]
}

ext.PhaseOp(ref.component("eval"), "import_module") {
    title = "Import module"
    phase = "eval"
    input_repr = "path or @package spec"
    output_repr = "Module"
    world_access = "tracked_world"
    failure_mode = "source_diagnostics"
    statement = "Resolves an import or include path relative to the importing file, or a package spec to its manifest entrypoint, and evaluates the target source."
    calls = [ref.component("eval").operation("eval_source")]
    post = [
        "Package imports read `typst.toml` through World and evaluate the manifest's entrypoint."
        "A file already on the route is rejected as `cyclic import`."
    ]
    errors = {
        CyclicImport = "The target file is already being evaluated on this route."
        FileError = "World failed to provide the file or package (not found, access denied, network failure)."
        PackageManifest = "The package manifest is missing, malformed, or incompatible with the compiler version."
    }
    satisfies = [ref.requirement("package_imports")]
    preserves = [ref.invariant("cyclic_imports_rejected")]
}

impl.Bind(ref.component("eval").operation("import_module")) {
    code = [
        impl.symbol("import", file = "crates/typst-eval/src/import.rs", purpose = "Dispatches between file and package imports.")
        impl.symbol("import_file", purpose = "Checks `route.contains` and evaluates the target source.")
        impl.symbol("import_package", purpose = "Resolves the manifest and imports the entrypoint.")
    ]
}

ael.Invariant("cyclic_imports_rejected") {
    title = "Cyclic imports rejected"
    category = "safety"
    statement = "Importing or including a file that is already on the evaluation route is a `cyclic import` error, never infinite recursion."
    scope = [ref.component("eval")]
}

impl.Bind(ref.invariant("cyclic_imports_rejected")) {
    verified_by = [impl.file("tests/suite/scripting/import.typ", purpose = "`import-cyclic` and `import-cyclic-in-other-file` expect `cyclic import`.")]
}

ael.Decision("closures_capture_by_value") {
    title = "Closures capture by value"
    statement = "At definition time the interpreter clones the values of all free variables a closure uses into the closure; calls start a fresh VM from those captures."
    rationale = "A closure call then depends only on its syntax, captures, and arguments, so comemo can reuse results even when the defining module is re-evaluated."
    governs = [ref.component("eval")]
    motivated_by = [ref.requirement("incremental_recompilation")]
    rejected_alternatives = {
        lexical_env_chain = "Capturing a live parent scope chain would tie every closure call to the enclosing module evaluation and defeat cross-edit memoization."
    }
}
