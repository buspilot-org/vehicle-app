package org.buspilot.cardata

import android.Manifest
import android.app.Activity
import android.app.AlertDialog
import android.content.ClipData
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import androidx.core.content.FileProvider
import java.io.File

/** Start and stop, the values so far, and the files to share or delete. English only: a tool for a test. */
class MainActivity : Activity() {
    private lateinit var toggle: Button
    private lateinit var text: TextView
    private lateinit var files: LinearLayout
    private val main = Handler(Looper.getMainLooper())
    private val tick = object : Runnable {
        override fun run() {
            show()
            main.postDelayed(this, 1000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val pad = (16 * resources.displayMetrics.density).toInt()
        val page = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad, pad, pad, pad)
        }
        page.addView(label("Shows what the connected car shares over Android Auto: speed, position, direction and compass, next to the phone's own values. Set it up while parked; do not use it while driving. Everything stays on this phone until you share it."))
        toggle = Button(this).apply { setOnClickListener { if (Check.now == null) begin() else end() } }
        page.addView(toggle)
        text = label("").apply { setTextIsSelectable(true) }
        page.addView(text)
        files = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        page.addView(files)
        setContentView(ScrollView(this).apply {
            fitsSystemWindows = true
            addView(page)
        })
    }

    override fun onStart() {
        super.onStart()
        tick.run()
        listFiles()
    }

    override fun onStop() {
        super.onStop()
        main.removeCallbacks(tick)
    }

    private fun label(s: String) = TextView(this).apply {
        text = s
        textSize = 16f
        setPadding(0, 16, 0, 16)
    }

    private fun granted(permission: String) = checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    /**
     * The car's speed in a question of its own: Android counts it as location.
     * With location allowed it then gives it without asking the person, but
     * asked for together with location it is left out, without a word.
     */
    private fun begin(asked: Int = 0) {
        val wanted = mutableListOf<String>()
        // Both, also when only the approximate one is allowed: Android asks for no upgrade else.
        if (!granted(Manifest.permission.ACCESS_FINE_LOCATION)) wanted += listOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && !granted(Manifest.permission.POST_NOTIFICATIONS)) wanted += Manifest.permission.POST_NOTIFICATIONS
        when {
            asked < 1 && wanted.isNotEmpty() -> requestPermissions(wanted.toTypedArray(), 1)
            asked < 2 && !granted(CAR_SPEED) -> requestPermissions(arrayOf(CAR_SPEED), 2)
            // Also without the car's speed: the result says so.
            else -> start()
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, results)
        // Empty: interrupted, no answer.
        if (results.isNotEmpty()) begin(asked = requestCode)
    }

    private fun start() {
        if (!granted(Manifest.permission.ACCESS_FINE_LOCATION)) {
            AlertDialog.Builder(this).setMessage("The check needs the phone's precise location, to compare the car's with it. You can allow it in the phone's settings for this app.").setPositiveButton("OK", null).show()
            return
        }
        RecordService.start(this)
        main.postDelayed(::show, 300)
    }

    private fun end() {
        RecordService.stop(this)
        main.postDelayed({
            show()
            listFiles()
        }, 300)
    }

    private fun show() {
        val run = Check.now
        toggle.text = if (run == null) "Start" else "Stop"
        text.text = when {
            run == null -> "No check is running. Tap Start, then open Car data check in the car."
            run.writes -> run.summary
            else -> "The phone is full: not everything is kept.\n\n${run.summary}"
        }
        files.visibility = if (run == null) View.VISIBLE else View.GONE
    }

    private fun listFiles() {
        files.removeAllViews()
        if (Check.now != null) return
        val all = Check.folder(this).listFiles()?.sortedByDescending { it.name }.orEmpty()
        for (summary in all.filter { it.name.endsWith(SUMMARY) }) {
            val name = summary.name.removeSuffix(SUMMARY)
            val values = File(summary.parentFile, "$name-values.csv")
            files.addView(label("\n$name\n${summary.readText()}").apply { setTextIsSelectable(true) })
            files.addView(Button(this).apply {
                text = "Share the summary (no places)"
                setOnClickListener { share(summary, "text/plain") }
            })
            files.addView(Button(this).apply {
                text = "Share all values (shows where you drove)"
                setOnClickListener { share(values, "text/csv") }
            })
            files.addView(Button(this).apply {
                text = "Delete"
                setOnClickListener { delete(summary, values) }
            })
        }
    }

    private fun share(file: File, type: String) {
        val uri = FileProvider.getUriForFile(this, "org.buspilot.cardata.files", file)
        val send = Intent(Intent.ACTION_SEND).setType(type).putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        send.clipData = ClipData.newRawUri(null, uri)
        startActivity(Intent.createChooser(send, null))
    }

    private fun delete(vararg gone: File) {
        AlertDialog.Builder(this).setMessage("Delete this check from the phone?").setNegativeButton("Cancel", null).setPositiveButton("Delete") { _, _ ->
            gone.forEach(File::delete)
            listFiles()
        }.show()
    }

    private companion object {
        const val SUMMARY = "-summary.txt"
    }
}
