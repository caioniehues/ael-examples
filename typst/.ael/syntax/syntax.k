# typst-syntax: lexer, error-tolerant parser, untyped syntax tree with typed AST view, span numbering, and incremental reparsing.

import ael
import ael.impl
import ael.ref
import ext

ael.Component("syntax") {
    title = "Syntax"
    parent = ref.component("compiler")
    runtime = "in_process_rust_crate"
    statement = "Lexes and parses Typst markup, code, and math into an untyped concrete syntax tree with numbered spans, offers a typed AST view, and reparses edits incrementally."
    description = "Parsing is a pure `&str -> SyntaxNode` function with no further dependencies; the same tree drives evaluation, syntax highlighting, and IDE analyses."
    implements = [ref.interface("typst_language")]
    uses = [
        ael.Use(ref.component("utils")) { purpose = "Uses the lean subset of typst-utils (hashing, `PicoStr` interning for file ids)." }
        ael.Use(ref.component("timing")) { purpose = "Optional `timing` feature instruments parsing." }
    ]
    forbids = [
        ael.Forbid(ref.component("library")) { reason = "typst-syntax is useful on its own (highlighters, formatters, linters) and must stay below the standard library.", per = [ref.constraint("lean_syntax_crate")] }
        ael.Forbid(ref.component("eval")) { reason = "Parsing is a pure function without further dependencies; the interpreter consumes the tree, never the reverse.", per = [ref.decision("four_phase_pipeline")] }
        ael.Forbid(ref.component("realize")) { reason = "Parsing precedes every later phase.", per = [ref.decision("four_phase_pipeline")] }
        ael.Forbid(ref.component("layout")) { reason = "Parsing precedes every later phase.", per = [ref.decision("four_phase_pipeline")] }
        ael.Forbid(ref.component("typst")) { reason = "The facade re-exports `typst::syntax`; a reverse edge is a crate cycle." }
        ael.Forbid(ref.component("exporters")) { reason = "Exporters only read spans from the tree; the parser never knows output formats." }
        ael.Forbid(ref.component("comemo")) { reason = "Parsing is plain recursive descent; memoization starts at module evaluation, keeping typst-syntax lean.", per = [ref.constraint("lean_syntax_crate")] }
    ]
    preserves = [ref.invariant("parse_never_fails"), ref.invariant("reparse_equals_full_parse"), ref.invariant("span_numbers_ordered"), ref.invariant("parser_depth_bounded")]
}

impl.Bind(ref.component("syntax")) {
    owns = [impl.glob("crates/typst-syntax/**", purpose = "Lexer, parser, reparser, syntax tree, AST, spans, sources, paths, and package specs.")]
    code = [
        impl.symbol("SyntaxNode", purpose = "Untyped, reference-counted concrete syntax tree node (leaf, inner, or error).")
        impl.symbol("Source", purpose = "Reference-counted source file pairing text, line index, and its numbered syntax tree.")
        impl.symbol("Span", purpose = "Packed span: a numbered node in a file, a raw byte range, or detached.")
    ]
}

ext.CargoFeature(ref.component("syntax"), "feature_timing") {
    title = "Syntax timing feature"
    cargo_feature = "timing"
    in_default_set = False
    set_at = "compile"
    values = ["off", "on"]
    default = "off"
    enables = ["dep:typst-timing"]
    statement = "Instruments `typst-syntax` parsing with `typst-timing` scopes; off by default so standalone syntax users omit timing overhead."
}

impl.Bind(ref.component("syntax").config("feature_timing")) {
    code = [impl.file("crates/typst-syntax/Cargo.toml", purpose = "Declares the optional `timing` feature.")]
}

ael.State(ref.component("syntax"), "source_tree") {
    title = "Source tree"
    form = "ir"
    persistence = "memory"
    access = "shared_read"
    concurrency = "single_owner"
    statement = "A `Source`'s text, line index, and root `SyntaxNode` whose nodes carry span numbers ordered by position within the file."
    consistency = "After every edit, the tree equals a fresh parse of the new text (ignoring spans) and span numbers stay ordered."
    preserves = [ref.invariant("reparse_equals_full_parse"), ref.invariant("span_numbers_ordered")]
}

impl.Bind(ref.component("syntax").state("source_tree")) {
    code = [impl.symbol("SourceInner", purpose = "Holds the id, text, `Lines` index, and root node behind the `Source` `Arc`.")]
}

ext.PhaseOp(ref.component("syntax"), "parse") {
    title = "Parse"
    interface = ref.interface("typst_language")
    phase = "parse"
    input_repr = "&str"
    output_repr = "SyntaxNode"
    failure_mode = "error_nodes"
    statement = "Parses a whole file as markup (or a string as code or math) into a concrete syntax tree that keeps whitespace and comments."
    effects = {forbids = ["io"]}
    post = [
        "Returns a tree for every input; syntax errors become error nodes with messages and hints."
        "The tree's full text equals the input."
        "Nesting deeper than `MAX_DEPTH` becomes an error node instead of recursing further."
    ]
    preserves = [ref.invariant("parse_never_fails"), ref.invariant("parser_depth_bounded")]
}

impl.Bind(ref.component("syntax").operation("parse")) {
    code = [
        impl.symbol("parse", file = "crates/typst-syntax/src/parser.rs", purpose = "Parses top-level markup.")
        impl.symbol("parse_code", purpose = "Parses a code string (used by `eval_string`).")
        impl.symbol("parse_math", purpose = "Parses a math string.")
    ]
}

ext.PhaseOp(ref.component("syntax"), "edit_source") {
    title = "Edit source"
    phase = "parse"
    input_repr = "Source + byte range + replacement"
    output_repr = "Source"
    failure_mode = "error_nodes"
    statement = "Replaces a byte range in a source and reparses the smallest enclosing markup run or code/content block, falling back to a full reparse, then renumbers spans locally."
    reads = [ref.component("syntax").state("source_tree")]
    writes = [ref.component("syntax").state("source_tree")]
    effects = {forbids = ["io"]}
    pre = ["The replaced range lies on character boundaries of the current text."]
    post = [
        "Returns the byte range of the tree that was reparsed."
        "Span numbers outside the reparsed region stay the same, so memoized results keyed on them remain reusable."
        "The resulting tree equals a fresh parse of the edited text."
    ]
    preserves = [ref.invariant("reparse_equals_full_parse"), ref.invariant("span_numbers_ordered")]
    satisfies = [ref.requirement("incremental_recompilation")]
}

impl.Bind(ref.component("syntax").operation("edit_source")) {
    code = [
        impl.symbol("Source::edit", file = "crates/typst-syntax/src/source.rs", purpose = "Edits text and line index, then calls the reparser.")
        impl.symbol("reparse", purpose = "Finds the smallest reparsable subtree and replaces it, falling back to a full parse.")
    ]
    verified_by = [
        impl.symbol("test_reparse_markup", purpose = "Compares incremental and full parses for markup edits.")
        impl.symbol("test_reparse_block", purpose = "Compares incremental and full parses for code and content block edits.")
        impl.symbol("test_source_file_edit", purpose = "Checks the line index after edits.")
    ]
}

ael.Invariant("parse_never_fails") {
    title = "Parsing never fails"
    category = "safety"
    statement = "The parser returns a syntax tree for every input string and never panics; syntax errors are embedded as error nodes so highlighting and IDE features keep working on broken code."
    scope = [ref.component("syntax")]
}

impl.Bind(ref.invariant("parse_never_fails")) {
    verified_by = [
        impl.file("tests/fuzz/src/bin/parse.rs", purpose = "libFuzzer target that parses arbitrary strings.")
        impl.file("tests/suite/syntax/panics.typ", purpose = "Inputs that used to panic the parser now produce errors.")
    ]
}

ael.Invariant("reparse_equals_full_parse") {
    title = "Incremental reparse equals full parse"
    category = "consistency"
    statement = "After `Source::edit`, the tree is equal (ignoring span numbers) to the tree a full parse of the new text would produce."
    scope = [ref.component("syntax")]
}

impl.Bind(ref.invariant("reparse_equals_full_parse")) {
    verified_by = [
        impl.symbol("test_reparse_markup", purpose = "Asserts incremental and full parses agree for markup edits.")
        impl.symbol("test_reparse_nested_code", purpose = "Asserts agreement for edits in nested code blocks.")
        impl.symbol("test_reparse_unclosed_embedded", purpose = "Asserts agreement when an edit unbalances embedded code.")
    ]
}

ael.Invariant("span_numbers_ordered") {
    title = "Span numbers ordered"
    category = "consistency"
    statement = "Span numbers in a file's tree increase in tree order, so the node for a span is found by binary descent, and local renumbering after an edit keeps neighbours' numbers stable."
    scope = [ref.component("syntax")]
}

impl.Bind(ref.invariant("span_numbers_ordered")) {
    verified_by = [
        impl.symbol("test_numberize_basic", purpose = "Checks ordered numbering of a fresh tree.")
        impl.symbol("test_numberize_replace", purpose = "Checks renumbering within the replaced interval.")
        impl.symbol("test_numberize_insertion", purpose = "Checks renumbering when an insertion exhausts the available interval.")
    ]
}

ext.BoundedRecursion("parser_depth_bounded") {
    title = "Parser depth bounded"
    category = "safety"
    limit = 256
    limit_symbol = "MAX_DEPTH"
    on_exceed = "error_node"
    message = "maximum parsing depth exceeded"
    statement = "Recursive descent stops at 256 levels of nesting and wraps the rest in an error node, so deeply nested input cannot overflow the stack."
    scope = [ref.component("syntax")]
}

impl.Bind(ref.invariant("parser_depth_bounded")) {
    verified_by = [impl.file("tests/suite/syntax/depth.typ", purpose = "Balanced, unbalanced, arrow, and unary nesting each report `maximum parsing depth exceeded`.")]
}

ael.Decision("untyped_cst_typed_ast") {
    title = "Untyped CST with typed AST view"
    statement = "The parser produces an untyped tree where any node can have any `SyntaxKind`; `ast` provides a typed layer over it for the interpreter."
    rationale = "An untyped tree makes it easy to attach spans to every node and to traverse the tree for highlighting and IDE analyses, while the typed view gives the interpreter a classical AST."
    governs = [ref.component("syntax")]
    rejected_alternatives = {
        typed_tree_with_visitors = "A strongly typed tree needs visitor machinery for highlighting and IDE traversals and complicates attaching spans to every node."
    }
}
