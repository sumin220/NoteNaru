package personal.notenaru

/** Whitelist of native insertion actions. Never edits, deletes, rewrites or navigates the canvas. */
class InsertPlan(val fileName: String, val pdf: Boolean) {
    /** Only editor windows identify the note; insertion menus/pickers are temporary. */
    class EditorSession<T>(private val window: Int, private val anchor: T?) {
        fun accepts(isEditor: Boolean, window: Int, anchor: T?): Boolean =
            !isEditor || (window == this.window && (this.anchor == null || anchor == this.anchor))
    }
    data class Node(val id: String = "", val text: String = "", val enabled: Boolean = true, val identity: String = "")
    enum class Stage { IDLE, MENU, SOURCE, PICKER, CONFIRM, RETURN, PHOTO_MODE, PHOTO_VERIFY, REVIEW, STOPPED }
    var stage = Stage.IDLE; private set
    var title = ""; private set
    var failure = ""; private set
    private var deadline = 0L
    private var searchStep = 0
    private var identity = ""
    private var selected = false
    private var pickerSeen = false
    private var positionChosen = false
    fun start(pkg: String, nodes: List<Node>, now: Long): Boolean {
        if (stage != Stage.IDLE || pkg != NOTES || !editor(nodes) || fileName.isBlank()) return false
        title = uniqueId(nodes, "$NOTES:id/composer_toolbar_title")?.text.orEmpty()
        identity = uniqueId(nodes, "$NOTES:id/composer_toolbar_title")?.identity.orEmpty()
        stage = Stage.MENU; deadline = now + 120_000
        return true
    }
    fun next(pkg: String, nodes: List<Node>, now: Long, photoControls: List<Node> = emptyList()): String {
        if (stage in listOf(Stage.IDLE, Stage.REVIEW, Stage.STOPPED)) return ""
        if (now > deadline) return stop("삽입 대기 시간 초과. 중복 방지를 위해 재시도하지 않습니다")
        if (pkg.isEmpty()) return ""
        if (pkg != NOTES && pkg != FILES) return stop("예상하지 못한 앱. 현재 화면을 확인하세요")
        val currentTitle = uniqueId(nodes, "$NOTES:id/composer_toolbar_title")
        if (pkg == NOTES && currentTitle != null && currentTitle.text != title) return stop("대상 노트가 변경되었습니다")
        if (pkg == NOTES && currentTitle != null && identity.isNotEmpty() && currentTitle.identity != identity) return stop("대상 노트 편집 세션이 변경되었습니다")
        if (pkg == FILES && stage == Stage.PICKER) pickerSeen = true
        if (pdf && stage in listOf(Stage.PICKER, Stage.CONFIRM, Stage.RETURN) && pkg == NOTES && uniqueLabel(nodes, listOf("현재 페이지 뒤", "After current page")) != null && !positionChosen) {
            positionChosen = true
            return "after_current"
        }
        if (pkg == NOTES && editor(nodes) && stage == Stage.PICKER && pickerSeen && !selected) return stop("파일 선택이 취소되었습니다. 삽입 완료로 처리하지 않습니다")
        when (stage) {
            Stage.MENU -> if (pkg == NOTES && uniqueLabel(nodes, if (pdf) listOf("PDF") else listOf("이미지", "Image")) != null) {
                stage = if (pdf) Stage.PICKER else Stage.SOURCE
                return if (pdf) "pdf" else "image"
            }
            Stage.SOURCE -> if (pkg == NOTES && uniqueLabel(nodes, listOf("내 파일", "My Files")) != null) { stage = Stage.PICKER; return "myfiles" }
            Stage.PICKER -> if (pkg == FILES) {
                if (uniqueLabel(nodes, listOf(fileName)) != null) { selected = true; stage = Stage.CONFIRM; return "file" }
                if (searchStep == 0 && uniqueId(nodes, "$FILES:id/menu_search") != null) { searchStep = 1; return "search" }
                if (searchStep == 1 && uniqueId(nodes, "$FILES:id/search_src_text") != null) { searchStep = 2; return "query" }
            }
            Stage.CONFIRM -> {
                if (pkg == FILES && uniqueId(nodes, "$FILES:id/menu_done") != null) { stage = Stage.RETURN; return "done" }
                if (pkg == NOTES && editor(nodes)) return returned()
            }
            Stage.RETURN -> if (pkg == NOTES && editor(nodes)) return returned()
            Stage.PHOTO_MODE, Stage.PHOTO_VERIFY -> if (pkg == NOTES && editor(nodes)) {
                // The opposite action proves that the newly selected photo is free
                // to move. Never select another image or toggle back to inline mode.
                val controls = photoControls.filter { it.id == PHOTO_MODE_CONTROL }
                if (controls.size == 1 && uniqueLabel(controls, listOf("텍스트와 함께 이동", "Move with text")) != null) {
                    stage = Stage.REVIEW; return "review"
                }
                // The native action can close its toolbar. This is only a
                // return-for-review signal, never proof of visual placement.
                if (stage == Stage.PHOTO_VERIFY && controls.isEmpty()) {
                    stage = Stage.REVIEW; return "review"
                }
                if (stage == Stage.PHOTO_MODE && controls.size == 1 && uniqueLabel(controls, listOf("자유롭게 이동", "Move freely")) != null) {
                    stage = Stage.PHOTO_VERIFY; return "free_move"
                }
            }
            else -> Unit
        }
        return ""
    }
    private fun returned(): String {
        stage = if (pdf) Stage.REVIEW else Stage.PHOTO_MODE
        return if (pdf) "review" else ""
    }
    fun stop(reason: String): String { failure = reason; stage = Stage.STOPPED; return "stop" }
    companion object {
        const val NOTES = "com.samsung.android.app.notes"
        const val FILES = "com.sec.android.app.myfiles"
        const val PHOTO_MODE_CONTROL = "native_photo_movement_action"
        fun uniqueId(nodes: List<Node>, id: String) = nodes.filter { it.enabled && it.id == id }.singleOrNull()
        fun uniqueLabel(nodes: List<Node>, labels: List<String>) = nodes.filter { it.enabled && it.text in labels }.singleOrNull()
        fun editor(nodes: List<Node>): Boolean {
            // Samsung's source chooser includes the underlying editor toolbar in its
            // accessibility tree, but owns a temporary window. It is not a new editor.
            val insertionPopup = nodes.any {
                it.enabled && (
                    it.id == "$NOTES:id/name" && it.text in listOf("내 파일", "My Files", "갤러리", "Gallery") ||
                    it.id == "$NOTES:id/item_text" && it.text in listOf("이미지", "Image", "PDF")
                )
            }
            return !insertionPopup && uniqueId(nodes, "$NOTES:id/action_add") != null &&
                uniqueId(nodes, "$NOTES:id/composer_toolbar_title") != null
        }
    }
}
