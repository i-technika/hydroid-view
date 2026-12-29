package com.itechnika.hydroid.view.golden

import android.util.Log
import android.view.View
import android.view.View.MeasureSpec
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Test
import org.junit.runner.RunWith
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.PrintStream
import java.util.concurrent.atomic.AtomicReference
import kotlin.concurrent.thread
import kotlin.random.Random

/**
 * Dumps where Android puts the views of random trees, one file of files/golden/ for each layout.
 * scripts/pull_golden.py copies them to golden/data/, where GoldenTest.cpp compares hydroid-view with
 * them. golden/README.md says what the lines are.
 */
@RunWith(AndroidJUnit4::class)
class LayoutDumpTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val all =
        listOf(Kind.FRAME, Kind.LINEAR, Kind.RELATIVE, Kind.TABLE, Kind.GRID, Kind.CONSTRAINT)

    @Test fun frame() = dump("frame", Kind.FRAME)
    @Test fun linear() = dump("linear", Kind.LINEAR)
    @Test fun relative() = dump("relative", Kind.RELATIVE)
    @Test fun table() = dump("table", Kind.TABLE)
    @Test fun grid() = dump("grid", Kind.GRID)
    @Test fun constraint() = dump("constraint", Kind.CONSTRAINT)
    @Test fun helpers() = dump("helpers", Kind.CONSTRAINT, helpers = true)

    /** Flows, and what is connected to them, with nothing changed but the width. */
    @Test fun flows() = dump("flows", Kind.CONSTRAINT, helpers = true, flows = true)

    /** Tables with tables and other layouts in them, and requests of views that are gone. */
    @Test fun tables() =
        dump("tables", Kind.TABLE, all + listOf(Kind.TABLE, Kind.TABLE, Kind.TABLE), tables = true)

    /** Each layout in each other. */
    @Test fun mixed() = dump("mixed", null, all)

    private fun dump(
        name: String, root: Kind?, nested: List<Kind> = listOfNotNull(root), helpers: Boolean = false,
        flows: Boolean = false, tables: Boolean = false,
    ) {
        val file = File(context.filesDir, "golden/$name.txt")
        file.parentFile!!.mkdirs()
        var failed = 0
        val console = System.err
        System.setErr(solverErrors)
        file.bufferedWriter().use { out ->
            for (case in 0 until CASES) {
                fun once() = timed("$name $case") { done ->
                    // A case only depends on its number.
                    val random = Random(name.hashCode() * 31 + case)
                    val tree =
                        Tree(context, random, root ?: all.random(random), nested, helpers, flows, tables)
                    case(random, tree, flows, done)
                }
                var lines = once()
                for (again in 1 until TIMES) if (!lines[0].startsWith("X")) lines = same(lines, once())
                if (lines[0].startsWith("X")) ++failed
                out.write("C $case\n")
                for (line in lines) out.write("$line\n")
            }
        }
        System.setErr(console)
        check(failed < CASES / 10) { "$failed cases of $name failed" }
    }

    /**
     * The layouts both have. A ConstraintLayout goes through what is connected to a view in the order of
     * a HashSet, so that where some views are is by chance.
     */
    private fun same(lines: List<String>, others: List<String>): List<String> {
        if (lines == others) return lines
        val count = lines.zip(others).takeWhile { (line, other) -> line == other }.size
        Log.i(TAG, "By chance: ${lines.getOrNull(count)} or ${others.getOrNull(count)}")
        val last = lines.subList(0, count).indexOfLast { it.startsWith("F") }
        return if (last < 0) listOf("X Chance") else lines.subList(0, last + 1)
    }

    /**
     * The last lines [work] gives, or why there are none: Android does not take all of the trees, as one
     * whose baseline is that of a view with none, and a ConstraintLayout can be busy with one forever.
     */
    private fun timed(name: String, work: ((List<String>) -> Unit) -> Unit): List<String> {
        val done = AtomicReference<List<String>>()
        var problem = "Timeout"
        val thread = thread(isDaemon = true) {
            try {
                work(done::set)
            } catch (e: RuntimeException) {
                Log.w(TAG, name, e)
                problem = e.javaClass.simpleName
            }
        }
        thread.join(TIMEOUT_MILLIS)
        if (thread.isAlive) {
            Log.w(TAG, "$name does not end:\n" + thread.stackTrace.joinToString("\n"))
        }
        return done.get() ?: listOf("X $problem")
    }

    /**
     * A ConstraintLayout catches what its solver throws, prints it, and goes on with what is left of the
     * equations, those of the next layout included. Where the views are then says nothing.
     */
    private val solverErrors = object : PrintStream(ByteArrayOutputStream()) {
        @Volatile var any = false

        override fun println(value: Any?) {
            any = true
        }
    }

    /** Calls [done] with all lines so far once Android takes the tree, and after each round of changes. */
    private fun case(
        random: Random, tree: Tree, flows: Boolean, done: (List<String>) -> Unit,
    ) {
        val lines = tree.lines.mapTo(ArrayList()) { it.toString() }
        solverErrors.any = false
        fun pass(width: Int, height: Int) {
            val view = tree.root
            view.measure(width, height)
            view.layout(0, 0, view.measuredWidth, view.measuredHeight)
            if (solverErrors.any) throw IllegalStateException("The solver has failed")
            lines += "M $width $height ${view.measuredWidthAndState} ${view.measuredHeightAndState}"
            lines += tree.nodes.joinToString(" ", "F ") { frame(it.view, view) }
        }
        fun spec(): Int {
            val size = random.nextInt(50, 420)
            return when (random.nextInt(10)) {
                in 0..4 -> MeasureSpec.makeMeasureSpec(size, MeasureSpec.EXACTLY)
                in 5..7 -> MeasureSpec.makeMeasureSpec(size, MeasureSpec.AT_MOST)
                else -> MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED)
            }
        }
        val firstWidth = spec()
        val firstHeight = spec()
        pass(firstWidth, firstHeight)
        if (flows) {
            repeat(3) {
                // Android may have another answer once all is measured and connected again.
                val width = spec()
                pass(width, firstHeight)
                lines += tree.requestLayouts()
                pass(width, firstHeight)
            }
            done(lines.toList())
            return
        }
        // The same views again: with another size, and with another view in them.
        val width = spec()
        val height = spec()
        pass(width, height)
        val leaves = tree.nodes.indices.filter { tree.nodes[it].view is Leaf }
        if (leaves.isNotEmpty()) {
            val index = leaves.random(random)
            val leaf = tree.nodes[index].view as Leaf
            leaf.wantedWidth = random.nextInt(0, 160)
            leaf.wantedHeight = random.nextInt(0, 90)
            leaf.requestLayout()
            lines += "S $index L${leaf.wantedWidth},${leaf.wantedHeight},${leaf.area},${leaf.ownBaseline}"
            pass(width, height)
        }
        done(lines.toList())
        // Then with other changes, up to the first Android does not take.
        repeat(2) {
            repeat(random.nextInt(1, 4)) { lines += tree.change() }
            if (random.nextBoolean()) pass(width, height) else pass(spec(), spec())
            done(lines.toList())
        }
    }

    /**
     * "-" for a view that is gone, and "." for one in such a view, which stay where they were, or that is
     * not in the tree any more.
     */
    private fun frame(view: View, root: View): String {
        if (view.visibility == View.GONE) return "-"
        var parent = view.parent as? View
        while (parent != null) {
            if (parent.visibility == View.GONE) return "."
            if (parent.parent == null && parent !== root) return "."
            parent = parent.parent as? View
        }
        if (view.parent == null && view !== root) return "."
        return "${view.left},${view.top},${view.right},${view.bottom}"
    }

    private companion object {
        const val CASES = 400
        /** How often each of them is laid out, to see what is by chance. */
        const val TIMES = 8
        const val TAG = "LayoutDump"
        const val TIMEOUT_MILLIS = 3000L
    }
}
