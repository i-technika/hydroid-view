package com.itechnika.hydroid.view.golden

import android.content.Context
import android.graphics.drawable.ColorDrawable
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.FrameLayout
import android.widget.GridLayout
import android.widget.LinearLayout
import android.widget.RelativeLayout
import android.widget.Space
import android.widget.TableLayout
import android.widget.TableRow
import androidx.constraintlayout.helper.widget.Flow
import androidx.constraintlayout.widget.Barrier
import androidx.constraintlayout.widget.ConstraintHelper
import androidx.constraintlayout.widget.ConstraintLayout
import androidx.constraintlayout.widget.Group
import androidx.constraintlayout.widget.Guideline
import androidx.constraintlayout.widget.Placeholder
import kotlin.random.Random

/** A view with a content of its own, as GoldenTest.cpp has it. */
class Leaf(context: Context) : View(context) {
    var wantedWidth = 0
    var wantedHeight = 0
    /** If not 0 the height is what gives this area, as that of a text. */
    var area = 0
    var ownBaseline = -1

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val width = resolveSizeAndState(maxOf(wantedWidth, suggestedMinimumWidth), widthMeasureSpec, 0)
        val got = maxOf(width and MEASURED_SIZE_MASK, 1)
        val height = if (area == 0) wantedHeight else (area + got - 1) / got
        setMeasuredDimension(
            width, resolveSizeAndState(maxOf(height, suggestedMinimumHeight), heightMeasureSpec, 0))
    }

    override fun getBaseline() = ownBaseline
}

/** The kinds of hydroid_view.h. */
enum class Kind(val number: Int) {
    LEAF(0), FRAME(2), LINEAR(3), RELATIVE(4), TABLE(5), TABLE_ROW(6), GRID(7), SPACE(8),
    CONSTRAINT(10), GUIDELINE(11), PLACEHOLDER(12), BARRIER(13), GROUP(14), FLOW(15),
}

/**
 * Random views. Each has a line that says how to make the same one with the C API: see
 * golden/README.md for what is in it.
 */
class Tree(
    private val context: Context, private val random: Random, rootKind: Kind,
    /** What the children of the first two levels can be, apart from leaves. */
    private val nested: List<Kind>,
    /** Whether a ConstraintLayout has guidelines, barriers and so on. */
    private val withHelpers: Boolean,
    /** Whether each ConstraintLayout has a flow, with more to it and with other views connected to it. */
    private val withFlows: Boolean = false,
    /** Whether a table has other layouts than rows in it, and views that are gone request layouts. */
    private val withTables: Boolean = false,
) {
    class Node(val view: View, var line: StringBuilder) {
        /** Where the view was at first, and how to make other params for it there. */
        var home: ViewGroup? = null
        var params: ((Node) -> ViewGroup.LayoutParams)? = null
        /** The same for one that is something only to this very layout, as a guideline. */
        var ownParams: ((Node) -> ViewGroup.LayoutParams)? = null

        fun put(token: String) {
            line.append(' ').append(token)
        }
    }

    val nodes = ArrayList<Node>()
    val lines = ArrayList<StringBuilder>()
    private var nextId = 1
    private val contents = HashMap<Node, Int>()

    /** Whether the views were laid out, and are changed now. */
    private var changing = false

    private fun chance(percent: Int) = random.nextInt(100) < percent
    private fun <T> pick(vararg values: T) = values[random.nextInt(values.size)]
    private fun flag(value: Boolean) = if (value) 1 else 0

    // ---- Views

    /** Makes a view, has [add] put it in its parent, and then makes its children. */
    private fun make(
        kind: Kind, depth: Int, start: String = "V $depth", add: ((Node) -> Unit)?,
    ): Node {
        val view = when (kind) {
            Kind.LEAF -> Leaf(context)
            Kind.FRAME -> FrameLayout(context)
            Kind.LINEAR -> LinearLayout(context)
            Kind.RELATIVE -> RelativeLayout(context)
            Kind.TABLE -> TableLayout(context)
            Kind.TABLE_ROW -> TableRow(context)
            Kind.GRID -> GridLayout(context)
            Kind.SPACE -> Space(context)
            Kind.CONSTRAINT -> ConstraintLayout(context)
            Kind.GUIDELINE -> Guideline(context)
            Kind.PLACEHOLDER -> Placeholder(context)
            Kind.BARRIER -> Barrier(context)
            Kind.GROUP -> Group(context)
            Kind.FLOW -> Flow(context)
        }
        val line = StringBuilder("$start ${kind.number}")
        val node = Node(view, line)
        lines += line
        nodes += node
        if (view is Leaf) setUp(node, view)
        val inParent = depth > 0 && (kind == Kind.LEAF || view is ViewGroup)
        if (inParent && chance(20)) {
            node.int(0, pick(View.INVISIBLE, View.GONE)) { view.visibility = it }
        }
        if (view !is ConstraintHelper && view !is Guideline && chance(12)) {
            node.int(1, random.nextInt(120)) { view.minimumWidth = it }
            node.int(2, random.nextInt(120)) { view.minimumHeight = it }
        }
        if (view is ViewGroup && chance(35)) {
            val sides = List(4) { random.nextInt(25) }
            val (a, b, c, d) = sides
            if (chance(50)) {
                node.put("P${sides.joinToString(",")}")
                view.setPadding(a, b, c, d)
            } else {
                node.put("Q${sides.joinToString(",")}")
                view.setPaddingRelative(a, b, c, d)
            }
        }
        // After the padding. In the other order Android resolves the relative padding of children for the
        // wrong direction, if they inherit it: a view whose direction is resolved and whose padding is
        // not has them resolve theirs, before they know their direction. No layout from XML is that way.
        if (depth == 0) {
            node.int(3, flag(chance(if (withFlows) 60 else 40))) { view.layoutDirection = it }
        } else if (inParent && chance(8)) {
            node.int(3, flag(chance(50))) { view.layoutDirection = it }
        }
        when (view) {
            is TableRow -> setUpLinear(node, view)
            is TableLayout -> setUpTable(node, view)
            is LinearLayout -> {
                node.int(300, random.nextInt(2)) { view.orientation = it }
                setUpLinear(node, view)
                if (chance(20)) node.float(306, pick(1f, 2f, 3.5f)) { view.weightSum = it }
                if (chance(20)) node.int(304, 1) { view.isMeasureWithLargestChildEnabled = true }
            }
            is FrameLayout -> if (chance(30)) node.int(200, 1) { view.measureAllChildren = true }
            is RelativeLayout -> if (chance(30)) node.int(400, gravity()) { view.gravity = it }
            is GridLayout -> setUpGrid(node, view)
            is ConstraintLayout -> setUpConstraint(node, view)
        }
        add?.invoke(node)
        node.home = view.parent as? ViewGroup
        when (view) {
            is TableRow -> repeat(random.nextInt(1, 5)) { child(depth, view) { rowParams(it) } }
            is TableLayout -> repeat(random.nextInt(1, 5)) {
                val kind = when {
                    withTables && depth < 2 && chance(35) -> pick(*nested.toTypedArray())
                    chance(85) -> Kind.TABLE_ROW
                    else -> Kind.LEAF
                }
                make(kind, depth + 1) { row ->
                    row.params = ::tableParams
                    view.addView(row.view, tableParams(row))
                }
            }
            is LinearLayout -> repeat(random.nextInt(1, 6)) { child(depth, view) { linearParams(it) } }
            is FrameLayout -> repeat(random.nextInt(1, 5)) { child(depth, view) { frameParams(it) } }
            is RelativeLayout -> addRelative(view, depth)
            is GridLayout -> addGrid(view, depth)
            is ConstraintLayout -> addConstraint(view, depth)
        }
        return node
    }

    private fun child(depth: Int, parent: ViewGroup, id: Int = 0, params: (Node) -> ViewGroup.LayoutParams): Node {
        val kind = when {
            depth < 2 && chance(18) -> pick(*nested.toTypedArray())
            chance(5) -> Kind.SPACE
            else -> Kind.LEAF
        }
        return make(kind, depth + 1) {
            if (id != 0) it.id(id)
            it.params = params
            parent.addView(it.view, params(it))
        }
    }

    private fun Node.id(id: Int) = int(4, id) { view.id = it }

    private inline fun Node.int(attr: Int, value: Int, set: (Int) -> Unit) {
        put("i$attr=$value")
        set(value)
    }

    private inline fun Node.float(attr: Int, value: Float, set: (Float) -> Unit) {
        put("f$attr=$value")
        set(value)
    }

    private fun setUp(node: Node, leaf: Leaf) {
        leaf.wantedWidth = random.nextInt(0, 160)
        leaf.wantedHeight = random.nextInt(0, 90)
        if (chance(25)) leaf.area = random.nextInt(500, 9000)
        if (chance(40)) leaf.ownBaseline = random.nextInt(0, 50)
        node.put("L${leaf.wantedWidth},${leaf.wantedHeight},${leaf.area},${leaf.ownBaseline}")
    }

    private fun gravity(): Int {
        val horizontal = pick(0, 1, 3, 5, 7, 0x00800003, 0x00800005)
        val vertical = pick(0, 0x10, 0x30, 0x50, 0x70)
        return horizontal or vertical
    }

    // ---- Params of any parent

    private fun size() = when (random.nextInt(100)) {
        in 0..44 -> WRAP_CONTENT
        in 45..64 -> MATCH_PARENT
        else -> random.nextInt(0, 180)
    }

    private fun Node.params(kind: Int, params: ViewGroup.LayoutParams) = put("p$kind,${params.width},${params.height}")

    private inline fun Node.param(attr: Int, value: Int, set: (Int) -> Unit) {
        put("a$attr=$value")
        set(value)
    }

    private fun Node.margins(params: ViewGroup.MarginLayoutParams) {
        if (!chance(40)) return
        fun margin() = if (chance(10)) -random.nextInt(1, 15) else random.nextInt(0, 30)
        if (chance(70)) param(100, margin()) { params.leftMargin = it }
        if (chance(70)) param(101, margin()) { params.topMargin = it }
        if (chance(70)) param(102, margin()) { params.rightMargin = it }
        if (chance(70)) param(103, margin()) { params.bottomMargin = it }
        // A view that comes to a parent with a direction gets its own later in Android than here, and
        // params that were resolved for the wrong one before have lost margins.
        val resolved = view.isLayoutDirectionResolved
        if (changing && params is ConstraintLayout.LayoutParams && !resolved) return
        if (chance(30)) param(104, margin()) { params.marginStart = it }
        if (chance(30)) param(105, margin()) { params.marginEnd = it }
    }

    private fun frameParams(node: Node): FrameLayout.LayoutParams {
        val params = FrameLayout.LayoutParams(size(), size())
        node.params(2, params)
        node.margins(params)
        if (chance(60)) node.param(200, gravity()) { params.gravity = it }
        return params
    }

    private fun linear(node: Node, kind: Int, params: LinearLayout.LayoutParams) {
        node.params(kind, params)
        node.margins(params)
        if (chance(35)) node.param(200, gravity()) { params.gravity = it }
        if (chance(40)) {
            params.weight = pick(0.5f, 1f, 2f)
            node.put("b300=${params.weight}")
        }
    }

    private fun linearParams(node: Node) =
        LinearLayout.LayoutParams(size(), size()).also { linear(node, 3, it) }

    private fun tableParams(node: Node) =
        TableLayout.LayoutParams(size(), size()).also { linear(node, 5, it) }

    private fun rowParams(node: Node) = TableRow.LayoutParams(size(), size()).also { params ->
        linear(node, 6, params)
        if (chance(20)) node.param(400, random.nextInt(5)) { params.column = it }
        if (chance(20)) node.param(401, random.nextInt(1, 4)) { params.span = it }
    }

    // ---- LinearLayout and TableLayout

    private fun setUpLinear(node: Node, layout: LinearLayout) {
        if (chance(50)) node.int(301, gravity()) { layout.gravity = it }
        if (chance(20)) node.int(302, 0) { layout.isBaselineAligned = false }
        if (chance(20)) {
            val width = random.nextInt(1, 12)
            val height = random.nextInt(1, 12)
            node.put("D$width,$height")
            layout.dividerDrawable = object : ColorDrawable() {
                override fun getIntrinsicWidth() = width
                override fun getIntrinsicHeight() = height
            }
            node.int(305, random.nextInt(8)) { layout.showDividers = it }
        }
    }

    private fun setUpTable(node: Node, table: TableLayout) {
        if (chance(20)) node.int(500, 1) { table.isShrinkAllColumns = true }
        if (chance(20)) node.int(501, 1) { table.isStretchAllColumns = true }
        for (column in 0..3) {
            if (chance(8)) {
                node.put("t0,$column")
                table.setColumnCollapsed(column, true)
            }
            if (chance(15)) {
                node.put("t1,$column")
                table.setColumnShrinkable(column, true)
            }
            if (chance(15)) {
                node.put("t2,$column")
                table.setColumnStretchable(column, true)
            }
        }
    }

    // ---- RelativeLayout

    private fun addRelative(layout: RelativeLayout, depth: Int) {
        val ids = List(random.nextInt(1, 7)) { nextId++ }
        // A child only depends on those before it here, for there to be no circle.
        val ranked = ids.shuffled(random)
        for (id in ids) {
            val before = ranked.subList(0, ranked.indexOf(id))
            child(depth, layout, id) { node ->
                val params = RelativeLayout.LayoutParams(size(), size())
                node.params(4, params)
                node.margins(params)
                fun rule(rule: Int, subject: Int) {
                    node.put("r$rule=$subject")
                    params.addRule(rule, subject)
                }
                if (before.isNotEmpty()) {
                    if (chance(35)) rule(pick(0, 1, 16, 17), before.random(random))
                    if (chance(35)) rule(pick(2, 3), before.random(random))
                    if (chance(10)) rule(4, before.random(random))
                    if (chance(25)) rule(pick(5, 7, 18, 19), before.random(random))
                    if (chance(20)) rule(pick(6, 8), before.random(random))
                }
                if (chance(30)) rule(pick(9, 11, 20, 21), RelativeLayout.TRUE)
                if (chance(30)) rule(pick(10, 12), RelativeLayout.TRUE)
                if (chance(20)) rule(pick(13, 14, 15), RelativeLayout.TRUE)
                if (chance(15)) node.param(500, 1) { params.alignWithParent = true }
                params
            }
        }
        if (chance(15)) {
            val node = nodes.first { it.view === layout }
            node.int(401, ids.random(random)) { layout.setIgnoreGravity(it) }
        }
    }

    // ---- GridLayout

    /** By the numbers of hydroid::view::GridLayout::Alignment, where the first is that of no alignment. */
    private val alignments = listOf(
        // The next two are START and END as well.
        null, GridLayout.TOP, GridLayout.BOTTOM, GridLayout.LEFT, GridLayout.RIGHT, GridLayout.CENTER,
        GridLayout.BASELINE, GridLayout.FILL)

    private fun setUpGrid(node: Node, grid: GridLayout) {
        if (chance(40)) node.int(600, 1) { grid.orientation = it }
        if (chance(60)) node.int(601, random.nextInt(2, 5)) { grid.rowCount = it }
        if (chance(80)) node.int(602, random.nextInt(2, 5)) { grid.columnCount = it }
        if (chance(30)) node.int(605, 0) { grid.alignmentMode = it }
        if (chance(20)) node.int(606, 0) { grid.isRowOrderPreserved = false }
        if (chance(20)) node.int(607, 0) { grid.isColumnOrderPreserved = false }
        if (chance(25)) {
            val gap = context.resources.displayMetrics.density * 8
            node.int(604, gap.toInt()) {}
            node.int(603, 1) { grid.useDefaultMargins = true }
        }
    }

    private fun spec(node: Node, column: Boolean, count: Int): GridLayout.Spec {
        val limit = if (count > 0) count else 4
        val size = if (chance(75)) 1 else random.nextInt(1, limit + 1)
        val start = if (chance(65)) GridLayout.UNDEFINED else random.nextInt(0, limit - size + 1)
        // Only the rows have a baseline.
        val alignment = if (chance(50)) 0 else pick(1, 2, if (column) 3 else 6, if (column) 4 else 6, 5, 7)
        val weight = if (chance(20)) pick(1f, 2f) else 0f
        node.put("g${flag(column)}=$start,$size,$alignment,$weight")
        val value = alignments[alignment] ?: return GridLayout.spec(start, size, weight)
        return GridLayout.spec(start, size, value, weight)
    }

    private fun addGrid(grid: GridLayout, depth: Int) {
        // With no children these are what was set, or less than 0.
        val rows = grid.rowCount
        val columns = grid.columnCount
        repeat(random.nextInt(1, 8)) {
            child(depth, grid) { node ->
                val params = GridLayout.LayoutParams()
                params.width = size()
                params.height = size()
                node.params(7, params)
                node.margins(params)
                params.rowSpec = spec(node, false, rows)
                params.columnSpec = spec(node, true, columns)
                if (chance(10)) node.param(200, gravity()) { params.setGravity(it) }
                params
            }
        }
    }

    // ---- ConstraintLayout

    private fun setUpConstraint(node: Node, layout: ConstraintLayout) {
        if (chance(10)) node.int(700, random.nextInt(250)) { layout.minWidth = it }
        if (chance(10)) node.int(701, random.nextInt(250)) { layout.minHeight = it }
        if (chance(10)) node.int(702, random.nextInt(50, 300)) { layout.maxWidth = it }
        if (chance(10)) node.int(703, random.nextInt(50, 300)) { layout.maxHeight = it }
    }

    private inner class Constraints(val node: Node, width: Int, height: Int) {
        val params = ConstraintLayout.LayoutParams(width, height)

        init {
            node.params(8, params)
        }

        fun int(attr: Int, value: Int) {
            node.put("c$attr=$value")
            val on = value != 0
            with(params) {
                when (attr) {
                    0 -> leftToLeft = value
                    1 -> leftToRight = value
                    2 -> rightToLeft = value
                    3 -> rightToRight = value
                    4 -> startToStart = value
                    5 -> startToEnd = value
                    6 -> endToStart = value
                    7 -> endToEnd = value
                    8 -> topToTop = value
                    9 -> topToBottom = value
                    10 -> bottomToTop = value
                    11 -> bottomToBottom = value
                    12 -> baselineToBaseline = value
                    13 -> baselineToTop = value
                    14 -> baselineToBottom = value
                    15 -> circleConstraint = value
                    16 -> circleRadius = value
                    17 -> baselineMargin = value
                    18 -> goneLeftMargin = value
                    19 -> goneTopMargin = value
                    20 -> goneRightMargin = value
                    21 -> goneBottomMargin = value
                    22 -> goneStartMargin = value
                    23 -> goneEndMargin = value
                    24 -> goneBaselineMargin = value
                    40 -> horizontalChainStyle = value
                    41 -> verticalChainStyle = value
                    42 -> matchConstraintDefaultWidth = value
                    43 -> matchConstraintDefaultHeight = value
                    44 -> matchConstraintMinWidth = value
                    45 -> matchConstraintMinHeight = value
                    46 -> matchConstraintMaxWidth = value
                    47 -> matchConstraintMaxHeight = value
                    48 -> constrainedWidth = on
                    49 -> constrainedHeight = on
                    50 -> wrapBehaviorInParent = value
                    51 -> orientation = value
                    52 -> guideBegin = value
                    53 -> guideEnd = value
                    54 -> guidelineUseRtl = on
                    else -> error("no attribute $attr")
                }
            }
        }

        fun float(attr: Int, value: Float) {
            node.put("d$attr=$value")
            with(params) {
                when (attr) {
                    80 -> circleAngle = value
                    81 -> horizontalBias = value
                    82 -> verticalBias = value
                    83 -> horizontalWeight = value
                    84 -> verticalWeight = value
                    85 -> matchConstraintPercentWidth = value
                    86 -> matchConstraintPercentHeight = value
                    87 -> guidePercent = value
                    else -> error("no attribute $attr")
                }
            }
        }

        fun ratio(value: String) {
            node.put("R$value")
            params.dimensionRatio = value
        }
    }

    /** What a side can be connected to: a view has two sides in a direction, and a line one place. */
    private class Target(val id: Int, val line: Boolean)

    private fun constraintSize() = when (random.nextInt(100)) {
        in 0..39 -> WRAP_CONTENT
        in 40..69 -> 0
        in 70..75 -> MATCH_PARENT
        else -> random.nextInt(1, 150)
    }

    /** Connects the sides of one direction, whose attributes start at [first] or, for a start and an end, 4. */
    private fun Constraints.connect(vertical: Boolean, targets: List<Target>) {
        val relative = !vertical && chance(30)
        val first = if (vertical) 8 else if (relative) 4 else 0
        fun near() {
            val target = targets.random(random)
            int(first + if (target.id != 0 && chance(65)) 1 else 0, target.id)
        }
        fun far() {
            val target = targets.random(random)
            int(first + if (target.id != 0 && chance(65)) 2 else 3, target.id)
        }
        when (random.nextInt(100)) {
            in 0..49 -> {
                near()
                far()
            }
            in 50..74 -> near()
            in 75..89 -> far()
        }
    }

    private fun Constraints.details() {
        if (chance(25)) float(81, pick(0f, 0.2f, 0.75f, 1f))
        if (chance(25)) float(82, pick(0f, 0.2f, 0.75f, 1f))
        if (chance(15)) int(48, 1)
        if (chance(15)) int(49, 1)
        if (params.width == 0) {
            if (chance(30)) int(42, pick(1, 2))
            if (chance(15)) int(44, random.nextInt(80))
            if (chance(15)) int(46, random.nextInt(20, 200))
            if (params.matchConstraintDefaultWidth == 2) float(85, pick(0.25f, 0.5f, 1f))
        }
        if (params.height == 0) {
            if (chance(30)) int(43, pick(1, 2))
            if (chance(15)) int(45, random.nextInt(80))
            if (chance(15)) int(47, random.nextInt(20, 200))
            if (params.matchConstraintDefaultHeight == 2) float(86, pick(0.25f, 0.5f, 1f))
        }
        if ((params.width == 0 || params.height == 0) && chance(25)) {
            ratio(pick("1:1", "16:9", "W,2:1", "H,1:2", "0.75", "w,3:4"))
        }
        if (chance(20)) for (attr in 18..23) if (chance(40)) int(attr, random.nextInt(30))
        if (chance(6)) int(50, random.nextInt(4))
    }

    private fun addConstraint(layout: ConstraintLayout, depth: Int) {
        val views = List(random.nextInt(1, 7)) { nextId++ }
        val ranked = views.shuffled(random)
        val adds = ArrayList<() -> Unit>()

        // Lines of each direction, and those only the views after some others can be connected to.
        val lines = listOf(ArrayList<Pair<Target, Int>>(), ArrayList())
        val inFlow = HashSet<Int>()
        if (withHelpers) {
            repeat(random.nextInt(3)) {
                val id = nextId++
                val orientation = random.nextInt(2)
                lines[1 - orientation] += Target(id, true) to 0
                adds += { guideline(layout, depth, id, orientation) }
            }
            if (chance(50)) {
                val id = nextId++
                val some = random.nextInt(1, views.size + 1)
                val type = pick(0, 1, 2, 3, 5, 6)
                lines[flag(type == 2 || type == 3)] += Target(id, true) to some
                adds += { barrier(layout, depth, id, type, ranked.subList(0, some).filter { chance(80) }) }
            }
            if (views.size > 1 && (withFlows || chance(40))) {
                val members = views.filter { chance(70) }
                val id = nextId++
                inFlow += members
                if (withFlows) for (direction in lines) direction += Target(id, false) to 0
                adds += { flow(layout, depth, id, members) }
            }
        }

        // The chains, by the views in them, for each direction.
        val chained = List(2) { HashMap<Int, List<Int>>() }
        for (direction in 0..1) {
            val free = ranked.filter { it !in inFlow }
            if (free.size < 2 || !chance(35)) continue
            val start = random.nextInt(free.size - 1)
            val chain = free.subList(start, random.nextInt(start + 2, free.size + 1))
            for (id in chain) chained[direction][id] = chain
        }

        for (id in views) adds += {
            child(depth, layout, id) { node ->
                val constraints = Constraints(node, constraintSize(), constraintSize())
                node.margins(constraints.params)
                if (id !in inFlow) connect(constraints, id, ranked, lines, chained)
                constraints.details()
                constraints.params
            }
        }
        if (withHelpers && chance(20)) adds += {
            make(Kind.GROUP, depth + 1) { node ->
                node.id(nextId++)
                val members = views.filter { chance(40) }
                node.references(members)
                layout.addView(node.view, Constraints(node, WRAP_CONTENT, WRAP_CONTENT).params)
            }
        }
        val free = views.filter { it !in inFlow }
        if (withHelpers && free.isNotEmpty() && chance(20)) adds += {
            make(Kind.PLACEHOLDER, depth + 1) { node ->
                node.id(nextId++)
                node.ownParams = ::placeholderParams
                layout.addView(node.view, placeholderParams(node))
                contents[node] = free.random(random)
            }
        }
        for (add in adds.shuffled(random)) add()
    }

    private fun connect(
        constraints: Constraints, id: Int, ranked: List<Int>, lines: List<List<Pair<Target, Int>>>,
        chained: List<Map<Int, List<Int>>>,
    ) {
        val rank = ranked.indexOf(id)
        if (rank > 0 && chance(6)) {
            constraints.int(15, ranked[random.nextInt(rank)])
            constraints.int(16, random.nextInt(10, 100))
            constraints.float(80, random.nextInt(0, 8) * 45f)
            return
        }
        for (direction in 0..1) {
            val targets = listOf(Target(0, false), Target(0, false)) +
                ranked.subList(0, rank).map { Target(it, false) } +
                lines[direction].filter { it.second <= rank }.map { it.first }
            val chain = chained[direction][id]
            if (chain == null) {
                if (direction == 1 && rank > 0 && chance(12)) {
                    constraints.int(pick(12, 12, 13, 14), ranked[random.nextInt(rank)])
                    if (chance(30)) constraints.int(17, random.nextInt(20))
                    if (changing && chance(40)) constraints.int(24, random.nextInt(30))
                } else {
                    constraints.connect(direction == 1, targets)
                }
                continue
            }
            val at = chain.indexOf(id)
            val near = direction * 8
            val ends = targets.filter { it.id !in chain }
            if (at == 0) {
                val end = ends.random(random)
                constraints.int(near + if (end.id != 0 && chance(65)) 1 else 0, end.id)
                constraints.int(40 + direction, random.nextInt(3))
            } else {
                constraints.int(near + 1, chain[at - 1])
            }
            if (at == chain.size - 1) {
                constraints.int(near + 3, 0)
            } else {
                constraints.int(near + 2, chain[at + 1])
            }
            if (chance(30)) constraints.float(83 + direction, pick(0f, 1f, 2f))
        }
    }

    private fun Node.references(ids: List<Int>) {
        put("I${ids.joinToString(",")}")
        (view as ConstraintHelper).referencedIds = ids.toIntArray()
    }

    private fun guideline(layout: ConstraintLayout, depth: Int, id: Int, orientation: Int) {
        make(Kind.GUIDELINE, depth + 1) { node ->
            node.id(id)
            node.ownParams = { guidelineParams(it, orientation) }
            layout.addView(node.view, guidelineParams(node, orientation))
        }
    }

    private fun guidelineParams(node: Node, orientation: Int): ConstraintLayout.LayoutParams {
        val constraints = Constraints(node, WRAP_CONTENT, WRAP_CONTENT)
        constraints.int(51, orientation)
        when (random.nextInt(3)) {
            0 -> constraints.int(52, random.nextInt(150))
            1 -> constraints.int(53, random.nextInt(150))
            else -> constraints.float(87, pick(0f, 0.3f, 0.5f, 1f))
        }
        if (chance(20)) constraints.int(54, 0)
        return constraints.params
    }

    private fun placeholderParams(node: Node): ConstraintLayout.LayoutParams {
        val constraints = Constraints(node, WRAP_CONTENT, WRAP_CONTENT)
        node.margins(constraints.params)
        constraints.connect(false, listOf(Target(0, false)))
        constraints.connect(true, listOf(Target(0, false)))
        return constraints.params
    }

    private fun barrier(layout: ConstraintLayout, depth: Int, id: Int, type: Int, members: List<Int>) {
        make(Kind.BARRIER, depth + 1) { node ->
            val barrier = node.view as Barrier
            node.id(id)
            node.int(900, type) { barrier.type = it }
            if (chance(30)) node.int(901, 0) { barrier.allowsGoneWidget = false }
            if (chance(30)) node.int(902, random.nextInt(20)) { barrier.margin = it }
            node.references(members)
            layout.addView(barrier, Constraints(node, WRAP_CONTENT, WRAP_CONTENT).params)
        }
    }

    private fun flow(layout: ConstraintLayout, depth: Int, id: Int, members: List<Int>) {
        make(Kind.FLOW, depth + 1) { node ->
            val flow = node.view as Flow
            fun int(attr: Int, value: Int, set: (Int) -> Unit) {
                node.put("w$attr=$value")
                set(value)
            }
            fun bias(attr: Int, set: (Float) -> Unit) {
                val value = pick(0f, 0.25f, 0.8f, 1f)
                node.put("x$attr=$value")
                set(value)
            }
            node.id(id)
            if (chance(if (withFlows) 60 else 35)) int(0, 1, flow::setOrientation)
            val wrapMode = if (chance(80)) random.nextInt(4) else null
            if (wrapMode != null) int(1, wrapMode, flow::setWrapMode)
            if (chance(30)) int(2, random.nextInt(3), flow::setHorizontalAlign)
            if (chance(30)) int(3, random.nextInt(4), flow::setVerticalAlign)
            if (chance(50)) int(4, random.nextInt(20), flow::setHorizontalGap)
            if (chance(50)) int(5, random.nextInt(20), flow::setVerticalGap)
            if (chance(40)) int(6, random.nextInt(1, 4), flow::setMaxElementsWrap)
            if (chance(40)) int(7, random.nextInt(3), flow::setHorizontalStyle)
            if (chance(40)) int(8, random.nextInt(3), flow::setVerticalStyle)
            if (chance(10)) int(9, random.nextInt(3), flow::setFirstHorizontalStyle)
            if (chance(10)) int(10, random.nextInt(3), flow::setFirstVerticalStyle)
            if (chance(10)) int(11, random.nextInt(3), flow::setLastHorizontalStyle)
            if (chance(10)) int(12, random.nextInt(3), flow::setLastVerticalStyle)
            if (chance(30)) bias(20, flow::setHorizontalBias)
            if (chance(30)) bias(21, flow::setVerticalBias)
            if (chance(10)) bias(22, flow::setFirstHorizontalBias)
            if (chance(10)) bias(23, flow::setFirstVerticalBias)
            if (chance(10)) bias(24, flow::setLastHorizontalBias)
            if (chance(10)) bias(25, flow::setLastVerticalBias)
            if (chance(30)) {
                val sides = List(4) { random.nextInt(20) }
                node.put("P${sides.joinToString(",")}")
                flow.setPaddingLeft(sides[0])
                flow.setPaddingTop(sides[1])
                flow.setPaddingRight(sides[2])
                flow.setPaddingBottom(sides[3])
            }
            node.references(members)
            val constraints = Constraints(node, constraintSize(), constraintSize())
            node.margins(constraints.params)
            constraints.connect(false, listOf(Target(0, false)))
            constraints.connect(true, listOf(Target(0, false)))
            if (withFlows && chance(40)) constraints.details()
            layout.addView(flow, constraints.params)
        }
    }

    // ---- After all views are there

    /** What only works in Android once the view has its parent and the others: "S <index> <token>". */
    private fun setUpLater(index: Int) {
        val node = nodes[index]
        val view = node.view
        if (view is Group) {
            // Always, as Android has a group change its views only here or when a window has them.
            val visibility = if (chance(60)) pick(View.INVISIBLE, View.GONE) else View.VISIBLE
            lines += StringBuilder("S $index i0=$visibility")
            view.visibility = visibility
        }
        if (view is Placeholder) {
            val id = contents.getValue(node)
            lines += StringBuilder("S $index i800=$id")
            view.setContentId(id)
        }
    }

    // ---- After the views were laid out

    /** Has all constraints made again and all flows measured again, and gives the lines that say so. */
    fun requestLayouts(): List<String> {
        after.clear()
        for (view in nodes.map { it.view }) {
            val parent = view.parent
            if (parent is ConstraintLayout && (view is Flow || parent.getChildAt(0) === view)) requestLayout(view)
        }
        return after.toList()
    }

    /** Changes something, and gives the lines that say what. */
    fun change(): List<String> {
        changing = true
        after.clear()
        while (true) {
            if (withTables && chance(35)) return listOf(request() ?: continue)
            val line = when (random.nextInt(100)) {
                in 0..29 -> changeParams()
                in 30..41 -> remove()
                in 42..56 -> addLeaf()
                in 57..69 -> move()
                in 70..81 -> set(nodes.random(random)) { node ->
                    node.int(3, random.nextInt(3)) { node.view.layoutDirection = it }
                    connectAgain(node.view)
                }
                in 82..88 -> set(nodes.drop(1).filter(::hasOwnVisibility).randomOrNull(random)) { node ->
                    node.int(0, pick(View.VISIBLE, View.INVISIBLE, View.GONE)) { node.view.visibility = it }
                }
                in 89..91 -> changeOwn(nodes.filter { it.view is Placeholder }.randomOrNull(random))
                else -> changeOwn(nodes.random(random))
            }
            if (line != null) return listOf(line) + after
        }
    }

    // Where hydroid-view does more after a change than Android, the lines after it have both do that.

    private val after = ArrayList<String>()

    private fun requestLayout(view: View) {
        after += "S ${nodes.indexOfFirst { it.view === view }} l"
        view.requestLayout()
    }

    /**
     * A view that is gone keeps its request for a layout, so those above it do not hear of the ones of
     * the views in it. Android then has the sizes they were measured with before.
     */
    private fun tellAbove(parent: View) {
        val gone = generateSequence(parent) { it.parent as? View }.lastOrNull { it.visibility == View.GONE }
        (gone?.parent as? View)?.let(::requestLayout)
    }

    /**
     * A ConstraintLayout only makes its constraints again if one of its children has requested a layout,
     * and not for one that has left, or for another direction.
     */
    private fun connectAgain(changed: View) {
        for (view in nodes.map { it.view }) {
            if (view is TableRow && isIn(view, changed)) renewParams(view)
            if (view !is ConstraintLayout || view.childCount == 0) continue
            if (isIn(view, changed)) requestLayout(view.getChildAt(0))
        }
    }

    /** What a view was connected to in a ConstraintLayout goes on with that view, unless this ends it. */
    private fun disconnect(view: View) {
        (view.layoutParams as? ConstraintLayout.LayoutParams)?.reset()
    }

    /** The content of a placeholder stays out of the layout, even without that placeholder, unless this ends it. */
    private fun empty(placeholder: Placeholder) {
        val content = placeholder.content ?: return
        val visibility = content.visibility
        val id = content.id
        placeholder.setContentId(View.NO_ID)
        placeholder.setContentId(id)
        content.visibility = visibility
    }

    /**
     * The params of a child with a gravity to the right keep how far that is once it is one to the left,
     * as after a change of the direction, unless they are new ones.
     */
    private fun renewParams(row: TableRow) {
        for (index in 0 until row.childCount) {
            val child = row.getChildAt(index)
            val old = child.layoutParams as TableRow.LayoutParams
            if (!Gravity.isHorizontal(old.gravity)) continue
            child.layoutParams = TableRow.LayoutParams(old as ViewGroup.MarginLayoutParams).apply {
                column = old.column
                span = old.span
                weight = old.weight
                gravity = old.gravity
            }
            requestLayout(child)
        }
    }

    /** A TableRow only finds out which child is in which column again as children come and go. */
    private fun findColumns(row: TableRow) {
        val child = View(context)
        row.addView(child)
        row.removeView(child)
    }

    /**
     * What a table makes of the params of another layout. By itself Android leaves out all but the size,
     * and has a span of 0 in a row.
     */
    private fun tableParams(parent: ViewGroup, old: ViewGroup.LayoutParams): ViewGroup.LayoutParams {
        val margins = old as ViewGroup.MarginLayoutParams
        val params = when {
            parent is TableRow && old !is TableRow.LayoutParams ->
                TableRow.LayoutParams(margins).apply {
                    column = -1
                    span = 1
                }
            parent is TableLayout && old !is TableLayout.LayoutParams -> TableLayout.LayoutParams(margins)
            else -> return old
        }
        if (old is LinearLayout.LayoutParams) {
            params.weight = old.weight
            params.gravity = old.gravity
        }
        return params
    }

    private fun hasOwnVisibility(node: Node) =
        node.view is Leaf || node.view is ViewGroup || node.view is Group

    private fun set(node: Node?, change: (Node) -> Unit): String? {
        node ?: return null
        val start = "S ${nodes.indexOf(node)}"
        node.line = StringBuilder(start)
        change(node)
        if (node.line.length == start.length) return null
        (node.view.parent as? View)?.let(::tellAbove)
        return node.line.toString()
    }

    /**
     * Not of a barrier, a flow or a group: with other params Android does not have it as one, until it is
     * added to the layout again.
     */
    private fun changeParams(): String? {
        val nodes = nodes.filter { (it.params ?: it.ownParams) != null && it.view.parent === it.home }
        return set(nodes.randomOrNull(random)) {
            disconnect(it.view)
            it.view.layoutParams = (it.params ?: it.ownParams)!!(it)
            (it.home as? TableRow)?.let(::findColumns)
        }
    }

    /**
     * Of a view that is gone, which those above it hear of, or of one in it, which they do not where
     * that already has a request.
     */
    private fun request(): String? {
        val node = nodes.drop(1).filter { node ->
            node.view.parent != null &&
                generateSequence(node.view) { it.parent as? View }.any { it.visibility == View.GONE }
        }.randomOrNull(random) ?: return null
        node.view.requestLayout()
        return "S ${nodes.indexOf(node)} l"
    }

    private fun remove(): String? {
        val node = nodes.drop(1).filter { it.view.parent != null }.randomOrNull(random) ?: return null
        removeFromParent(node.view)
        return "R ${nodes.indexOf(node)}"
    }

    private fun removeFromParent(view: View) {
        val parent = view.parent as? ViewGroup ?: return
        for (index in 0 until parent.childCount) {
            val placeholder = parent.getChildAt(index) as? Placeholder ?: continue
            if (view === placeholder || view === placeholder.content) empty(placeholder)
        }
        disconnect(view)
        parent.removeView(view)
        if (parent is ConstraintLayout && parent.childCount > 0) requestLayout(parent.getChildAt(0))
        tellAbove(parent)
    }

    /** One with params as those of a view that is or was there. */
    private fun addLeaf(): String? {
        val like = nodes.filter { it.params != null }.randomOrNull(random) ?: return null
        val parent = like.home!!
        val index = random.nextInt(-1, parent.childCount + 1)
        val start = "A ${nodes.indexOfFirst { it.view === parent }} $index"
        return make(Kind.LEAF, 3, start) {
            it.params = like.params
            parent.addView(it.view, index, like.params!!(it))
            tellAbove(parent)
        }.line.toString()
    }

    /** Also takes back one that was removed. */
    private fun move(): String? {
        val node = nodes.drop(1).randomOrNull(random) ?: return null
        val view = node.view
        val parent = if (node.params == null || chance(70)) {
            node.home!!
        } else {
            // A TableRow that has left its table still has the widths of the columns of that one.
            nodes.map { it.view }.filterIsInstance<ViewGroup>()
                .filter { !isIn(it, view) && (view !is TableRow || it is TableLayout) }
                .randomOrNull(random) ?: return null
        }
        if (isIn(parent, view)) return null
        removeFromParent(view)
        val index = random.nextInt(-1, parent.childCount + 1)
        parent.addView(view, index, tableParams(parent, view.layoutParams))
        connectAgain(view)
        tellAbove(parent)
        return "B ${nodes.indexOf(node)} ${nodes.indexOfFirst { it.view === parent }} $index"
    }

    private fun isIn(view: View, other: View) =
        generateSequence(view) { it.parent as? View }.any { it === other }

    /** What only some views have. */
    private fun changeOwn(changed: Node?) = set(changed) { node ->
        when (val view = node.view) {
            is Leaf -> {
                setUp(node, view)
                view.requestLayout()
            }
            is Placeholder -> if (chance(50)) {
                node.int(801, pick(View.VISIBLE, View.INVISIBLE, View.GONE)) { view.emptyVisibility = it }
                requestLayout(view)
            } else {
                node.int(800, pick(-1, contents.getValue(node))) { view.setContentId(it) }
            }
            // A barrier, a flow or a group, which has the views it is about now changed the next time that
            // its own visibility is set.
            is ConstraintHelper -> {
                val views = nodes.filter { it.home === node.home && it.params != null && chance(50) }.map { it.view }
                // With none to show a flow in Android goes on with the largest it had, even if that is not
                // one of its own any more.
                if (view !is Flow || views.any { it.visibility != View.GONE }) {
                    node.references(views.map { it.id })
                    requestLayout(view)
                }
            }
            is LinearLayout -> if (chance(70)) {
                // Android throws for one with no baseline, but not for the first.
                val children = (0 until view.childCount).filter { it == 0 || view.getChildAt(it).baseline != -1 }
                if (children.isNotEmpty()) {
                    node.int(303, children.random(random)) { view.baselineAlignedChildIndex = it }
                }
            } else {
                node.int(301, gravity()) { view.gravity = it }
            }
            is ViewGroup -> {
                val sides = List(4) { random.nextInt(25) }
                node.put("P${sides.joinToString(",")}")
                view.setPadding(sides[0], sides[1], sides[2], sides[3])
            }
        }
    }

    // Last, as it needs all of the above.
    val root = make(rootKind, 0, add = null).view

    init {
        for (index in nodes.indices) setUpLater(index)
    }
}
