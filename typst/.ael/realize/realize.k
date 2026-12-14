# typst-realize: applies styling and show rules to produce flat lists of well-known, styled elements.

import ael
import ael.impl
import ael.ref
import ext

ael.Component("realize") {
    title = "Realization"
    parent = ref.component("compiler")
    runtime = "in_process_rust_crate"
    statement = "Recursively applies styles and show rules to content and groups the results (paragraphs, lists, citations) into a flat list of well-known elements paired with style chains."
    description = "Realization is shallow: content inside list items or containers is realized lazily when it is laid out."
    implements = [ref.interface("routines_table")]
    uses = [
        ael.Use(ref.component("library")) { purpose = "Uses `Engine`, routines types (`Arenas`, `Pair`, `RealizationKind`), and diagnostics." }
        ael.Use(ref.component("engine")) { purpose = "Checks show-rule nesting depth on `Route` and emits diagnostics." }
        ael.Use(ref.component("foundations")) { purpose = "Matches recipes and selectors against content and builds style chains." }
        ael.Use(ref.component("introspection")) { purpose = "Assigns locations with the split locator and emits start/end tags." }
        ael.Use(ref.component("layout_model")) { purpose = "Recognizes block, inline, page, and spacing elements while grouping." }
        ael.Use(ref.component("model")) { purpose = "Groups list items, terms, citations, and paragraphs." }
        ael.Use(ref.component("text")) { purpose = "Collapses spaces and handles smart quotes and line breaks." }
        ael.Use(ref.component("math_model")) { purpose = "Realizes math content for equations." }
        ael.Use(ref.component("html")) { purpose = "Asks the HTML tag tables whether an element groups into paragraphs or collapses whitespace." }
        ael.Use(ref.component("syntax")) { purpose = "Spans on realized content." }
        ael.Use(ref.component("utils")) { purpose = "`ListSet`, `SmallBitSet`, and slice helpers." }
        ael.Use(ref.component("timing")) { purpose = "Times realization." }
        ael.Use(ref.component("comemo")) { purpose = "Tracks inputs passed through `Engine` during realization." }
    ]
    forbids = [
        ael.Forbid(ref.component("eval")) { reason = "Show rule closures run through `Func::call` and the Routines table, never by importing the interpreter.", per = [ref.decision("routines_function_table")] }
        ael.Forbid(ref.component("layout")) { reason = "Layout calls realization through `Routines::realize`; realization must not depend on the layouter.", per = [ref.decision("routines_function_table")] }
        ael.Forbid(ref.component("typst")) { reason = "The facade wires `realize` into the Routines table; a reverse edge is a crate cycle." }
        ael.Forbid(ref.component("pdf")) { reason = "Realization produces styled elements for layout and HTML; it never depends on a binary output format." }
        ael.Forbid(ref.component("svg")) { reason = "Realization never depends on a binary output format." }
        ael.Forbid(ref.component("render")) { reason = "Realization never depends on a binary output format." }
        ael.Forbid(ref.component("bundle")) { reason = "typst-bundle realizes content through the Routines table; a reverse edge is a cycle." }
    ]
    preserves = [ref.invariant("route_nesting_bounded")]
}

impl.Bind(ref.component("realize")) {
    owns = [impl.glob("crates/typst-realize/**", purpose = "Show rule application, grouping rules, and space collapsing.")]
    code = [impl.file("crates/typst-realize/src/lib.rs", purpose = "Defines the grouping rules for document, fragment, paragraph, math, and bundle realization.")]
}

ext.RoutineOp(ref.component("realize"), "realize") {
    title = "Realize"
    interface = ref.interface("routines_table")
    routine = "realize"
    implemented_in = "typst-realize"
    called_from = ["typst-layout", "typst-html", "typst-library", "typst-bundle"]
    statement = "Realizes content of a given kind (document, fragment, paragraph, math, bundle) into a flat list of `(content, style chain)` pairs."
    calls = [ref.component("foundations").operation("call_func"), ref.component("engine").operation("check_nesting")]
    pre = [
        "The caller keeps `arenas` alive for as long as it uses the returned pairs."
        "For `RealizationKind::Document`, the caller passes mutable document info and format options to fill from `set document` rules."
    ]
    post = [
        "Every returned element is of a well-known type that the caller can lay out or convert."
        "Applying a show rule increases the route depth; exceeding 64 levels is an error."
        "For fragments, the caller learns whether the content was fully inline."
    ]
    errors = {
        MaxShowRuleDepth = "A show rule matches its own output or elements nest too deeply."
        ShowRuleError = "A user show rule closure failed."
    }
    preserves = [ref.invariant("route_nesting_bounded")]
}

impl.Bind(ref.component("realize").operation("realize")) {
    code = [impl.symbol("realize", purpose = "Entry point selecting grouping rules by realization kind.")]
    verified_by = [
        impl.file("tests/suite/styling/show.typ", purpose = "Show rule matching, recursion, and transformations.")
        impl.file("tests/suite/styling/show-set.typ", purpose = "Show-set rules and style precedence.")
    ]
}
