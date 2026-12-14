# typst-ide: autocompletion, hover tooltips, go-to-definition, expression tracing, and bidirectional source/preview jumps.

import ael
import ael.impl
import ael.ref
import ext

ael.Component("ide") {
    title = "IDE services"
    runtime = "in_process_rust_crate"
    statement = "Editor and language-server analyses built on top of the compiler: autocompletion, hover tooltips, go-to-definition, expression/import/label analysis, and bidirectional source/preview jumps."
    implements = [ref.interface("ide_world")]
    consumes = [ref.interface("compile_api"), ref.interface("world_trait")]
    satisfies = [ref.requirement("ide_services")]
    uses = [
        ael.Use(ref.component("typst")) { purpose = "Traces runtime values at a span via `typst::trace` and imports re-exported library/syntax types." }
        ael.Use(ref.component("eval")) { purpose = "Inspects closure captures (`CapturesVisitor`) and resolves module imports (`typst_eval::import`)." }
        ael.Use(ref.component("html")) { purpose = "Supports click/cursor jumps inside `HtmlDocument` trees and embedded frames." }
        ael.Use(ref.component("layout")) { purpose = "Supports click/cursor jumps on `PagedDocument` pages." }
        ael.Use(ref.component("utils")) { purpose = "Uses `PicoStr` and numeric rounding helpers." }
        ael.Use(ref.component("comemo")) { purpose = "Tracks inputs when invoking `typst_eval::import` or `BibliographyElem::keys`." }
    ]
    forbids = [
        ael.Forbid(ref.component("kit")) { reason = "Editors and language servers supply their own `IdeWorld`; typst-ide stays host-agnostic and wasm-embeddable.", per = [ref.decision("world_abstraction")] }
        ael.Forbid(ref.component("cli")) { reason = "typst-ide is a reusable library for editors, never coupled to the CLI binary." }
        ael.Forbid(ref.component("host_services")) { reason = "IDE analyses never touch disk or the network directly; package lists and file candidates arrive through `IdeWorld`.", per = [ref.decision("world_abstraction")] }
        ael.Forbid(ref.component("realize")) { reason = "IDE analyses inspect syntax trees, traced values, and compiled outputs without invoking realization directly." }
        ael.Forbid(ref.component("test_helper")) { reason = "The VS Code test helper is development tooling outside the Rust workspace." }
    ]
}

impl.Bind(ref.component("ide")) {
    owns = [impl.glob("crates/typst-ide/**", purpose = "IDE world trait, autocompletion, tooltips, go-to-definition, analysis helpers, and source/preview jumps.")]
    code = [
        impl.symbol("IdeWorld", file = "crates/typst-ide/src/lib.rs", purpose = "Extends `World` with optional package index and file listing hooks.")
        impl.symbol("Completion", file = "crates/typst-ide/src/complete.rs", purpose = "Autocompletion candidate with kind, label, snippet, and detail.")
        impl.symbol("Tooltip", file = "crates/typst-ide/src/tooltip.rs", purpose = "Hover tooltip content (plain text or Typst code).")
        impl.symbol("Definition", file = "crates/typst-ide/src/definition.rs", purpose = "Resolved jump target: source span, imported file, or standard library value.")
        impl.symbol("Jump", file = "crates/typst-ide/src/jump.rs", purpose = "Click-jump destination: file offset, external URL, or paged position.")
    ]
}

ext.PhaseOp(ref.component("ide"), "autocomplete") {
    title = "Autocomplete at cursor"
    interface = ref.interface("ide_world")
    phase = "ide"
    input_repr = "IdeWorld + optional Output + Source + cursor"
    output_repr = "replace offset + Completion list"
    world_access = "tracked_world"
    failure_mode = "infallible"
    statement = "Computes context-aware completions (field accesses, labels, imports, rules, parameters, files, packages, and markup/math/code scope) at a source cursor."
    calls = [ref.component("ide").operation("analyze_expression")]
    post = [
        "Returns `None` inside comments or when no leaf exists at the cursor."
        "Returns the byte offset from which completions apply alongside ranked candidates."
    ]
    satisfies = [ref.requirement("ide_services")]
}

impl.Bind(ref.component("ide").operation("autocomplete")) {
    code = [impl.symbol("autocomplete", file = "crates/typst-ide/src/complete.rs", purpose = "Dispatches specific completion contexts before general syntax-mode completions.")]
    verified_by = [
        impl.symbol("test_autocomplete_hash_expr", purpose = "Code expression completions after `#`.")
        impl.symbol("test_autocomplete_packages", purpose = "Package spec completions from `IdeWorld::packages`.")
        impl.symbol("test_autocomplete_file_path", purpose = "Relative and root file path completions from `IdeWorld::files`.")
        impl.symbol("test_autocomplete_ref_shorthand", purpose = "Reference label completions from the compiled document.")
    ]
}

ext.PhaseOp(ref.component("ide"), "tooltip") {
    title = "Hover tooltip"
    interface = ref.interface("ide_world")
    phase = "ide"
    input_repr = "IdeWorld + optional Output + Source + cursor"
    output_repr = "optional Tooltip"
    world_access = "tracked_world"
    failure_mode = "infallible"
    statement = "Describes the symbol, parameter, font, label, star import, expression value, or closure captures under the cursor."
    calls = [ref.component("ide").operation("analyze_expression")]
    post = [
        "Returns `None` on trivia or unanalyzable literals."
        "Deduplicates repeated traced values and appends `...` when more than `Sink::MAX_VALUES - 1` values were observed."
    ]
    satisfies = [ref.requirement("ide_services")]
}

impl.Bind(ref.component("ide").operation("tooltip")) {
    code = [impl.symbol("tooltip", file = "crates/typst-ide/src/tooltip.rs", purpose = "Tries parameter, font, label, import, expression, and closure tooltips in order.")]
    verified_by = [
        impl.symbol("test_tooltip", purpose = "Evaluated expression hover values.")
        impl.symbol("test_tooltip_closure", purpose = "Closure capture summary tooltips.")
        impl.symbol("test_tooltip_user_function", purpose = "User function and named parameter doc tooltips.")
        impl.symbol("test_tooltip_reference", purpose = "Label and reference caption tooltips.")
    ]
}

ext.PhaseOp(ref.component("ide"), "goto_definition") {
    title = "Go to definition"
    interface = ref.interface("ide_world")
    phase = "ide"
    input_repr = "IdeWorld + optional Output + Source + cursor"
    output_repr = "optional Definition"
    world_access = "tracked_world"
    failure_mode = "infallible"
    statement = "Resolves the identifier, import/include path, or reference under the cursor to a source span, target file, or standard library value."
    calls = [ref.component("ide").operation("analyze_expression")]
    post = ["Falls back from lexical bindings to traced runtime values and finally to the global standard library scope."]
    satisfies = [ref.requirement("ide_services")]
}

impl.Bind(ref.component("ide").operation("goto_definition")) {
    code = [impl.symbol("definition", file = "crates/typst-ide/src/definition.rs", purpose = "Resolves variable, callee, import/include, and reference targets.")]
    verified_by = [
        impl.symbol("test_definition_let", purpose = "Local variable and function definitions.")
        impl.symbol("test_definition_cross_file", purpose = "Cross-file imported symbol definitions.")
        impl.symbol("test_definition_import", purpose = "Import path jumping to the target file.")
        impl.symbol("test_definition_ref", purpose = "Reference jumping to its labelled element.")
        impl.symbol("test_definition_std", purpose = "Standard library symbol resolution.")
    ]
}

ext.PhaseOp(ref.component("ide"), "jump_source_preview") {
    title = "Source/preview jump"
    interface = ref.interface("ide_world")
    phase = "ide"
    input_repr = "PagedDocument | HtmlDocument + click or cursor"
    output_repr = "Jump | Vec<Position>"
    world_access = "tracked_world"
    failure_mode = "infallible"
    statement = "Maps a click in a paged or HTML preview back to a source file offset, URL, or internal link position, and maps a source cursor forward to preview positions."
    post = [
        "Click hit-testing checks links first, then traverses frame items in reverse paint order while inverting group transforms and clip paths."
        "HTML clicks translate character indices to UTF-8 byte offsets in the source file."
    ]
    satisfies = [ref.requirement("ide_services")]
}

impl.Bind(ref.component("ide").operation("jump_source_preview")) {
    code = [
        impl.symbol("jump_from_click", file = "crates/typst-ide/src/jump.rs", purpose = "Dispatches preview clicks for `PagedDocument` and `HtmlDocument`.")
        impl.symbol("jump_from_click_in_frame", file = "crates/typst-ide/src/jump.rs", purpose = "Hit-tests links, transformed/clipped groups, glyphs, shapes, and images.")
        impl.symbol("jump_from_cursor", file = "crates/typst-ide/src/jump.rs", purpose = "Finds rendered positions for the text-like leaf at the source cursor.")
    ]
    verified_by = [
        impl.symbol("test_jump_from_click", purpose = "Paged frame glyph and box click jumps.")
        impl.symbol("test_jump_from_click_transform_clip", purpose = "Transform inversion and clip-path filtering on clicks.")
        impl.symbol("test_jump_from_click_html", purpose = "HTML DOM text click jumps.")
        impl.symbol("test_jump_from_click_html_offset_units", purpose = "UTF-8 multibyte character-to-byte offset mapping.")
        impl.symbol("test_jump_from_cursor", purpose = "Forward cursor-to-page jumps.")
    ]
}

ext.PhaseOp(ref.component("ide"), "analyze_expression") {
    title = "Analyze expression and imports"
    phase = "ide"
    input_repr = "IdeWorld + LinkedNode"
    output_repr = "traced values or imported Module"
    world_access = "tracked_world"
    failure_mode = "infallible"
    statement = "Evaluates literals directly, traces dynamic expressions through `typst::trace`, resolves imports via `typst_eval::import`, and falls back to std globals in dead code."
    calls = [ref.component("typst").operation("trace"), ref.component("eval").operation("import_module")]
    post = ["Returns an empty list or `None` on broken code instead of propagating compile errors."]
    satisfies = [ref.requirement("ide_services")]
}

impl.Bind(ref.component("ide").operation("analyze_expression")) {
    code = [
        impl.symbol("analyze_expr", file = "crates/typst-ide/src/analyze.rs", purpose = "Fast-paths literals and delegates dynamic expressions to `typst::trace`.")
        impl.symbol("analyze_import", file = "crates/typst-ide/src/analyze.rs", purpose = "Resolves an import source node into a module value.")
        impl.symbol("analyze_labels", file = "crates/typst-ide/src/analyze.rs", purpose = "Collects document labels and bibliography keys from an introspector.")
    ]
}

ael.Decision("ide_uses_compiler_tracing") {
    title = "IDE relies on compiler tracing instead of a separate type checker"
    statement = "`typst-ide` determines expression values for completions, tooltips, and go-to-definition by running incremental `typst::trace`, with static global fallback only for unexecuted dead code."
    rationale = "Typst is dynamically typed with show rules and metaprogramming; reusing the comemo-memoized compiler gives exact runtime values with minimal incremental cost and no diverging static evaluator."
    governs = [ref.component("ide"), ref.component("typst")]
    motivated_by = [ref.requirement("ide_services"), ref.requirement("incremental_recompilation")]
    rejected_alternatives = {
        separate_static_evaluator = "A parallel static evaluator would drift from `typst-eval` semantics and still fail on dynamic module imports and computed dictionaries."
    }
}
