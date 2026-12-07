package personal.notenaru

import android.content.Context
import android.content.ContentValues
import android.graphics.BitmapFactory
import android.graphics.pdf.PdfRenderer
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import org.json.JSONObject
import uniffi.notenaru_core.*
import java.io.File

/** Process-owned receiver, shared by setup UI and accessibility service. */
object Bridge {
    private var app: Context? = null
    var relay: Relay? = null; private set
    var error: String = ""; private set
    @Volatile var connected = false
        set(value) { field = value; relay?.setAccessibilityReady(value) }
    @Synchronized fun initialize(context: Context) {
        if (relay != null) return
        app = context.applicationContext
        try {
            val r = Relay(File(context.filesDir, "inbox").absolutePath)
            r.setAccessibilityReady(connected); r.start(8733u, pairingKey(context)); relay = r
            event("receiver_started", "encrypted LAN TCP port 8733")
        } catch (e: Exception) { error = e.message ?: "수신기 시작 실패" }
    }
    fun pairingKey(c: Context): String {
        val prefs = c.getSharedPreferences("pairing", 0)
        return prefs.getString("secret", null) ?: newPairingKey().also { check(prefs.edit().putString("secret", it).commit()) }
    }
    @Synchronized fun event(name: String, detail: String) {
        app?.let { File(it.filesDir, "events.jsonl").appendText(JSONObject().put("time_ms", System.currentTimeMillis()).put("event", name).put("detail", detail).toString() + "\n") }
    }
    fun publish() {
        val c = app ?: return; val r = relay ?: return; val t = r.status()
        if (t.state != "received") return
        // Own this transfer before doing IO; an explicit queue release cannot race publication.
        r.mark(t.id, "preparing", "원본 파일 검증·삽입 준비 중")
        var uri: android.net.Uri? = null
        try {
            val f = File(t.path)
            if (t.kind == "pdf") {
                ParcelFileDescriptor.open(f, ParcelFileDescriptor.MODE_READ_ONLY).use { fd -> PdfRenderer(fd).use { check(it.pageCount > 0) { "빈 PDF" } } }
            } else {
                val options = BitmapFactory.Options().also { it.inJustDecodeBounds = true }
                BitmapFactory.decodeFile(t.path, options)
                check(options.outWidth > 0 && options.outHeight > 0) { "사진 디코딩 실패" }
            }
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, t.name)
                put(MediaStore.MediaColumns.MIME_TYPE, if (t.kind == "pdf") "application/pdf" else if (t.kind == "png") "image/png" else "image/jpeg")
                put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/NoteNaru")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            uri = c.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: error("받은 파일 게시 실패")
            c.contentResolver.openOutputStream(uri)!!.use { out -> f.inputStream().use { it.copyTo(out) } }
            val digest = java.security.MessageDigest.getInstance("SHA-256")
            c.contentResolver.openInputStream(uri)!!.use { input -> val b = ByteArray(65536); while (true) { val n = input.read(b); if (n < 0) break; digest.update(b, 0, n) } }
            check(digest.digest().joinToString("") { "%02x".format(it) } == t.sha256) { "저장 파일 무결성 불일치" }
            values.clear(); values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            check(c.contentResolver.update(uri, values, null, null) == 1)
            r.mark(t.id, "ready", if (t.kind == "pdf") "PDF 준비 완료 · 현재 쪽 뒤 옵션이 제공되면 우선 선택. 기본 위치·배경 표시는 실기기 검증 필요" else "사진 준비 완료 · 삽입 직전 보고 있는 쪽에 추가")
            event("received_ready", "${t.id}; ${t.kind}; sha256=${t.sha256}; bytes=${t.bytes}")
        } catch (e: Exception) {
            uri?.let { c.contentResolver.delete(it, null, null) }
            r.mark(t.id, "failed_review_required", "파일 준비 실패: ${e.message}")
            event("prepare_failed", e.message ?: "unknown")
        }
    }
}
