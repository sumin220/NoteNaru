package personal.notenaru

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.graphics.Rect
import android.graphics.PixelFormat
import android.content.res.Configuration
import android.os.*
import android.view.*
import android.view.accessibility.*
import android.widget.*
import java.util.concurrent.Executors

class InsertService : AccessibilityService() {
    private val handler = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private lateinit var manager: WindowManager
    private var overlay: LinearLayout? = null
    private var overlayId = ""
    private var plan: InsertPlan? = null
    private var activeId = ""
    private var publishing = false
    private var editorSession: InsertPlan.EditorSession<AccessibilityNodeInfo>? = null
    private var editorWindow = -1
    private var overlayDark: Boolean? = null
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (::manager.isInitialized) hide()
    }
    override fun onServiceConnected() {
        Bridge.initialize(this); Bridge.connected = true
        manager = getSystemService(WINDOW_SERVICE) as WindowManager
        Bridge.event("accessibility_connected", "NoteNaru")
        // Android can reconnect the same service (including after UIAutomation).
        // Keep one loop; multiple root traversals can starve UI rendering.
        handler.removeCallbacks(tick)
        handler.post(tick)
    }
    private val tick = object : Runnable {
        override fun run() {
            try {
                val r = Bridge.relay
                if (r != null && r.status().state == "received" && !publishing) {
                    publishing = true
                    worker.execute { try { Bridge.publish() } catch (e: Exception) { Bridge.event("publication_stopped", e.message.orEmpty()) } finally { handler.post { publishing = false } } }
                }
                if (plan != null) advance() else refresh()
            } catch (e: Exception) { stop("삽입 처리 오류: ${e.message}") }
            handler.postDelayed(this, 350)
        }
    }
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // Menus and file pickers have their own windows. Validate the retained editor
        // when it is visible in advance(), rather than treating those events as a new note.
    }
    private fun nodes(root: AccessibilityNodeInfo): List<InsertPlan.Node> {
        val result = mutableListOf<InsertPlan.Node>()
        fun visit(n: AccessibilityNodeInfo) {
            if (n.isVisibleToUser) result += InsertPlan.Node(n.viewIdResourceName.orEmpty(), n.text?.toString().orEmpty(), n.isEnabled, if (Build.VERSION.SDK_INT >= 33) n.uniqueId.orEmpty() else "")
            for (i in 0 until n.childCount) n.getChild(i)?.let { visit(it) }
        }
        visit(root); return result
    }
    private fun refresh() {
        val t = Bridge.relay?.status() ?: return
        val root = rootInActiveWindow
        if (t.state == "returned_review_required") {
            // Result verification belongs in the test record/history. Keep the
            // writing surface clear and do not require a second confirmation tap.
            hide()
            return
        }
        val show = t.state == "ready" && root?.packageName?.toString() == InsertPlan.NOTES && InsertPlan.editor(nodes(root))
        if (!show) { hide(); return }
        val dark = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
        if (overlay != null && overlayId == t.id && overlayDark == dark) return
        overlayDark = dark
        hide()
        fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(12), dp(16), dp(12))
            background = android.graphics.drawable.GradientDrawable().apply {
                setColor(if (dark) 0xFF1C2230.toInt() else 0xFFFFFFFF.toInt())
                cornerRadius = dp(16).toFloat()
                setStroke(dp(1), if (dark) 0xFF525D72.toInt() else 0xFFD8DFED.toInt())
            }
            elevation = dp(6).toFloat()
        }
        val pdf = t.kind == "pdf"
        layout.addView(TextView(this).apply {
            text = receivedFileLabel(t.name, t.kind)
            setTextColor(if (dark) 0xFFFFFFFF.toInt() else 0xFF17202A.toInt())
            textSize = 14f
            maxLines = 1
            maxWidth = dp(260)
            ellipsize = android.text.TextUtils.TruncateAt.END
            setTypeface(typeface, android.graphics.Typeface.BOLD)
        })
        layout.addView(TextView(this).apply { text = if (pdf) "PDF · 기본 가져오기 위치\n배경 표시가 바뀔 수 있음" else "사진 · 현재 보고 있는 쪽"; setTextColor(if (dark) 0xFFFFFFFF.toInt() else 0xFF17202A.toInt()); textSize = 14f })
        layout.addView(Button(this).apply { setTextColor(0xFFFFFFFF.toInt()); backgroundTintList = android.content.res.ColorStateList.valueOf(0xFF2D5BDB.toInt()); minHeight = dp(48); textSize = 16f; text = if (pdf) "PDF 삽입" else "사진 삽입"; contentDescription = "NoteNaru 받은 파일 삽입"; setOnClickListener { begin() } })
        manager.addView(layout, WindowManager.LayoutParams(-2, -2, WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY, WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL, PixelFormat.TRANSLUCENT).apply { gravity = Gravity.END or Gravity.CENTER_VERTICAL; x = dp(24) })
        overlay = layout; overlayId = t.id
        // The insertion action must be visible even when background animation
        // frames are paused or a service has just reconnected.
        layout.alpha = 1f
        Bridge.event("insert_button_visible", "${t.id}; received_ready -> real display observation required")
        if (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE != 0) {
            layout.postDelayed({
                if (overlay === layout) Bridge.event("insert_overlay_render_state", "${t.id}; alpha=${layout.alpha}; shown=${layout.isShown}; attached=${layout.isAttachedToWindow}; size=${layout.width}x${layout.height}")
            }, 500)
        }
    }
    private fun hide() { overlay?.let { it.animate().cancel(); manager.removeView(it) }; overlay = null; overlayId = "" }
    private fun begin() {
        val r = Bridge.relay ?: return; val t = r.status(); if (t.state != "ready" || plan != null) return
        val root = rootInActiveWindow ?: return
        val candidate = InsertPlan(t.name, t.kind == "pdf")
        if (!candidate.start(root.packageName?.toString().orEmpty(), nodes(root), SystemClock.elapsedRealtime())) return
        editorSession = InsertPlan.EditorSession(root.windowId,
            root.findAccessibilityNodeInfosByViewId("${InsertPlan.NOTES}:id/composer_fragment_container").singleOrNull()?.let { AccessibilityNodeInfo.obtain(it) })
        editorWindow = root.windowId
        r.mark(t.id, "inserting", "삼성노트에 삽입 중")
        activeId = t.id; plan = candidate; hide()
        Bridge.event("user_insert_tap", "${t.id}; note=${candidate.title}; native insertion requested; placement requires visual verification")
        if (!clickId(root, "${InsertPlan.NOTES}:id/action_add")) stop("삽입 메뉴를 열 수 없습니다") else Bridge.event("automated_action", "action_add")
    }
    private fun advance() {
        val p = plan ?: return
        val root = rootInActiveWindow
        if (root != null) {
            val isEditor = root.packageName?.toString() == InsertPlan.NOTES && InsertPlan.editor(nodes(root))
            val anchor = if (isEditor) root.findAccessibilityNodeInfosByViewId("${InsertPlan.NOTES}:id/composer_fragment_container").singleOrNull() else null
            if (editorSession?.accepts(isEditor, root.windowId, anchor) == false) {
                stop("대상 노트 편집 세션이 변경되었습니다. 같은 제목이어도 삽입을 중단합니다"); return
            }
        }
        // Samsung's image toolbar lives in a non-active child window. Restrict
        // inspection to the retained Notes editor and its own popup windows.
        val photoRoots = if (p.stage in listOf(InsertPlan.Stage.PHOTO_MODE, InsertPlan.Stage.PHOTO_VERIFY)) windows
            .filter { it.type == AccessibilityWindowInfo.TYPE_APPLICATION && it.parent?.id == editorWindow }
            .mapNotNull { it.root }.filter { it.packageName?.toString() == InsertPlan.NOTES } else emptyList()
        val photoActions = photoRoots.flatMap { photoModeControls(it) }
        val action = p.next(root?.packageName?.toString().orEmpty(), root?.let { nodes(it) }.orEmpty(), SystemClock.elapsedRealtime(), photoActions.map { InsertPlan.Node(InsertPlan.PHOTO_MODE_CONTROL, it.second) })
        if (action.isEmpty()) return
        if (action == "stop") { stop(p.failure); return }
        if (action == "review") {
            Bridge.relay?.mark(activeId, "returned_review_required", "같은 노트 편집기로 돌아왔습니다. 실제 표시·위치·기존 내용은 화면 검증 필요")
            Bridge.event("returned_to_editor", "$activeId; note=${p.title}; NOT visual insertion completion")
            plan = null; hide()
            Toast.makeText(this, "노트에서 삽입 결과를 확인하세요", Toast.LENGTH_SHORT).show()
            return
        }
        if (root == null) return
        val ok = when (action) {
            "free_move" -> photoActions.filter { it.second in listOf("자유롭게 이동", "Move freely") }.singleOrNull()?.let { clickPhotoMode(it.first) } == true
            "after_current" -> clickLabel(root, listOf("현재 페이지 뒤", "After current page"))
            "image" -> clickLabel(root, listOf("이미지", "Image"))
            "pdf" -> clickLabel(root, listOf("PDF"))
            "myfiles" -> clickLabel(root, listOf("내 파일", "My Files"))
            "file" -> clickLabel(root, listOf(p.fileName))
            "search" -> clickId(root, "${InsertPlan.FILES}:id/menu_search")
            "done" -> clickId(root, "${InsertPlan.FILES}:id/menu_done")
            "query" -> root.findAccessibilityNodeInfosByViewId("${InsertPlan.FILES}:id/search_src_text").singleOrNull()?.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, Bundle().apply { putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, p.fileName) }) == true
            else -> false
        }
        if (!ok) stop("예상한 컨트롤 없음: $action") else Bridge.event("automated_action", "$activeId; $action")
    }
    private fun clickPhotoMode(node: AccessibilityNodeInfo): Boolean {
        if (click(node)) return true
        // Samsung's floating toolbar advertises ACTION_CLICK but can reject it.
        // Tap only the uniquely identified native action, using its live bounds.
        val bounds = Rect().also { node.getBoundsInScreen(it) }
        val windowBounds = Rect().also { node.window?.getBoundsInScreen(it) }
        if (!node.isVisibleToUser || !node.isEnabled || bounds.isEmpty || !windowBounds.contains(bounds)) return false
        val path = Path().apply { moveTo(bounds.exactCenterX(), bounds.exactCenterY()) }
        return dispatchGesture(GestureDescription.Builder().addStroke(GestureDescription.StrokeDescription(path, 0, 60)).build(), object : GestureResultCallback() {
            override fun onCancelled(gestureDescription: GestureDescription?) { stop("사진 이동 모드 전환이 취소되었습니다. 자동 재시도하지 않습니다") }
        }, handler)
    }
    private fun photoModeControls(root: AccessibilityNodeInfo): List<Pair<AccessibilityNodeInfo, String>> {
        val result = mutableListOf<Pair<AccessibilityNodeInfo, String>>()
        val labels = listOf("자유롭게 이동", "텍스트와 함께 이동", "Move freely", "Move with text")
        fun visit(n: AccessibilityNodeInfo) {
            // Samsung exposes the toolbar action on a clickable container's
            // description; its TextView child can be omitted from service trees.
            val label = n.contentDescription?.toString().orEmpty()
            if (n.isVisibleToUser && n.isEnabled && n.isClickable && label in labels) result += n to label
            for (i in 0 until n.childCount) n.getChild(i)?.let { visit(it) }
        }
        visit(root)
        return result.distinctBy { it.first }
    }
    private fun clickId(root: AccessibilityNodeInfo, id: String) = root.findAccessibilityNodeInfosByViewId(id).filter { it.isVisibleToUser && it.isEnabled }.singleOrNull()?.let { click(it) } ?: false
    private fun clickLabel(root: AccessibilityNodeInfo, labels: List<String>): Boolean {
        val found = mutableListOf<AccessibilityNodeInfo>()
        fun visit(n: AccessibilityNodeInfo) { if (n.isVisibleToUser && n.isEnabled && n.text?.toString() in labels) found += n; for (i in 0 until n.childCount) n.getChild(i)?.let { visit(it) } }
        visit(root); return found.singleOrNull()?.let { click(it) } ?: false
    }
    private fun click(node: AccessibilityNodeInfo): Boolean {
        var current: AccessibilityNodeInfo? = node
        repeat(5) { val n = current ?: return false; if (n.isVisibleToUser && n.isEnabled && n.isClickable) return n.performAction(AccessibilityNodeInfo.ACTION_CLICK); current = n.parent }
        return false
    }
    private fun stop(reason: String) {
        if (plan != null) {
            runCatching { Bridge.relay?.mark(activeId, "failed_review_required", reason) }
            Bridge.event("insertion_stopped", "$activeId; $reason")
        }
        plan = null; if (::manager.isInitialized) hide()
    }
    override fun onInterrupt() { stop("접근성 서비스 중단. 결과 확인 필요") }
    override fun onDestroy() {
        Bridge.connected = false; stop("서비스 종료. 중복 방지를 위해 재시도하지 않습니다")
        handler.removeCallbacksAndMessages(null); worker.shutdown(); super.onDestroy()
    }
}
