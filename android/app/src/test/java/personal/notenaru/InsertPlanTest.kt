package personal.notenaru
import org.junit.Assert.*
import org.junit.Test

class InsertPlanTest {
    private val n = InsertPlan.NOTES
    private val f = InsertPlan.FILES
    private fun id(value: String) = InsertPlan.Node(id = value)
    private fun label(value: String) = InsertPlan.Node(text = value)
    private fun editor(title: String = "Mac Transfer Test") = listOf(id("$n:id/action_add"), InsertPlan.Node("$n:id/composer_toolbar_title", title))
    @Test fun photoAndOriginalPdfOnlyUseWhitelistedInsertionPath() {
        for (pdf in listOf(false, true)) {
            val session = InsertPlan.EditorSession(10, "original-editor")
            val p = InsertPlan(if (pdf) "unique.pdf" else "unique.png", pdf)
            assertTrue(p.start(n, editor(), 0))
            // Notes menus and My Files change windows before returning to the same editor.
            for (window in listOf(11, 12, 20)) assertTrue(session.accepts(false, window, null))
            assertEquals(if (pdf) "pdf" else "image", p.next(n, listOf(label(if (pdf) "PDF" else "이미지")), 1))
            if (!pdf) assertEquals("myfiles", p.next(n, listOf(label("내 파일")), 2))
            assertEquals("search", p.next(f, listOf(id("$f:id/menu_search")), 3))
            assertEquals("query", p.next(f, listOf(id("$f:id/search_src_text")), 4))
            assertEquals("", p.next(f, listOf(label("unrelated.pdf")), 5))
            assertEquals("file", p.next(f, listOf(label(p.fileName)), 6))
            assertEquals("done", p.next(f, listOf(id("$f:id/menu_done")), 7))
            assertTrue(session.accepts(true, 10, "original-editor"))
            assertEquals(if (pdf) "review" else "", p.next(n, editor(), 8))
            if (!pdf) {
                assertEquals("free_move", p.next(n, editor(), 9, listOf(InsertPlan.Node(InsertPlan.PHOTO_MODE_CONTROL, "자유롭게 이동"))))
                assertEquals("review", p.next(n, editor(), 10, listOf(InsertPlan.Node(InsertPlan.PHOTO_MODE_CONTROL, "텍스트와 함께 이동"))))
            }
            assertEquals("", p.next(n, editor(), 11))
            assertFalse(p.start(n, editor(), 10))
        }
    }
    private fun returnedPhoto(): InsertPlan {
        val p = InsertPlan("unique.png", false)
        assertTrue(p.start(n, editor(), 0))
        p.next(n, listOf(label("이미지")), 1)
        p.next(n, listOf(label("내 파일")), 2)
        p.next(f, listOf(label(p.fileName)), 3)
        p.next(f, listOf(id("$f:id/menu_done")), 4)
        assertEquals("", p.next(n, editor(), 5))
        return p
    }
    @Test fun photoRequiresWhitelistedModeControlAndNeverTogglesTwice() {
        val p = returnedPhoto()
        val free = InsertPlan.Node(InsertPlan.PHOTO_MODE_CONTROL, "자유롭게 이동")
        assertEquals("", p.next(n, editor(), 6, listOf(label("자유롭게 이동"))))
        assertEquals("", p.next(n, editor(), 7, listOf(free, free)))
        assertEquals("", p.next(n, editor(), 7, listOf(free, InsertPlan.Node(InsertPlan.PHOTO_MODE_CONTROL, "텍스트와 함께 이동"))))
        assertEquals("free_move", p.next(n, editor(), 8, listOf(free)))
        assertEquals("", p.next(n, editor(), 9, listOf(free)))
        assertEquals("stop", p.next(n, editor(), 120001))
    }
    @Test fun nativeModeActionCanDismissToolbarWithoutReselectingAnyImage() {
        val p = returnedPhoto()
        assertEquals("free_move", p.next(n, editor(), 6, listOf(InsertPlan.Node(InsertPlan.PHOTO_MODE_CONTROL, "자유롭게 이동"))))
        assertEquals("review", p.next(n, editor(), 7))
        assertEquals("", p.next(n, editor(), 8))
    }
    @Test fun alreadyFreePhotoNeedsNoToggle() {
        val p = returnedPhoto()
        assertEquals("review", p.next(n, editor(), 6, listOf(InsertPlan.Node(InsertPlan.PHOTO_MODE_CONTROL, "Move with text"))))
    }
    @Test fun changedEditorWindowOrAnchorIsRejectedEvenWithTheSameTitle() {
        val session = InsertPlan.EditorSession(10, "original-editor")
        assertFalse(session.accepts(true, 11, "original-editor"))
        assertFalse(session.accepts(true, 10, "different-editor"))
        assertFalse(session.accepts(true, 10, null))
        assertTrue(InsertPlan.EditorSession<String>(10, null).accepts(true, 10, null))
        assertFalse(InsertPlan.EditorSession<String>(10, null).accepts(true, 11, null))
    }
    @Test fun changedNoteUnexpectedAppAndTimeoutStopWithoutRetry() {
        for (mode in 0..2) {
            val p = InsertPlan("unique.png", false); assertTrue(p.start(n, editor(), 0))
            assertEquals("stop", when (mode) {
                0 -> p.next(n, editor("Another note"), 1)
                1 -> p.next("other.package", emptyList(), 1)
                else -> p.next(n, editor(), 120001)
            })
            assertEquals("", p.next(n, listOf(label("이미지")), 120002))
            assertFalse(p.start(n, editor(), 120003))
        }
    }
    @Test fun ambiguousOrDisabledEditorsCannotStartOrSelectFile() {
        assertTrue(InsertPlan("file.png", false).start(n, editor(""), 0))
        assertFalse(InsertPlan("file.png", false).start(n, editor() + id("$n:id/action_add"), 0))
        assertFalse(InsertPlan("file.png", false).start(n, editor().map { it.copy(enabled = false) }, 0))
        val p = InsertPlan("file.pdf", true); assertTrue(p.start(n, editor(), 0))
        assertEquals("pdf", p.next(n, listOf(label("PDF")), 1))
        assertEquals("", p.next(f, listOf(label("file.pdf"), label("file.pdf")), 2))
        assertEquals("", p.next(f, listOf(label("file.pdf").copy(enabled = false)), 3))
    }
    @Test fun sameTitleDifferentIdentityStops() {
        val first = editor().map { it.copy(identity = "note-A") }
        val second = editor().map { it.copy(identity = "note-B") }
        val p = InsertPlan("unique.png", false)
        assertTrue(p.start(n, first, 0))
        assertEquals("stop", p.next(n, second, 1))
    }
    @Test fun cancellationBeforeFileSelectionNeverBecomesReview() {
        val p = InsertPlan("unique.pdf", true)
        assertTrue(p.start(n, editor(), 0))
        assertEquals("pdf", p.next(n, listOf(label("PDF")), 1))
        assertEquals("", p.next(n, editor(), 2)) // picker transition is not cancellation
        p.next(f, emptyList(), 3)
        assertEquals("stop", p.next(n, editor(), 4))
        assertTrue(p.failure.contains("취소"))
    }
    @Test fun currentPagePositionOptionIsSelectedAtMostOnce() {
        val p = InsertPlan("unique.pdf", true)
        assertTrue(p.start(n, editor(), 0))
        assertEquals("pdf", p.next(n, listOf(label("PDF")), 1))
        assertEquals("after_current", p.next(n, listOf(label("현재 페이지 뒤")), 2))
        assertEquals("", p.next(n, listOf(label("현재 페이지 뒤")), 3))
    }
    @Test fun sourcePopupWithVisibleBackgroundToolbarIsNotAnotherEditor() {
        val session = InsertPlan.EditorSession(10, "original-editor")
        val p = InsertPlan("unique.png", false)
        assertTrue(p.start(n, editor(), 0))
        val menu = editor() + InsertPlan.Node("$n:id/item_text", "이미지")
        assertFalse(InsertPlan.editor(menu))
        assertTrue(session.accepts(InsertPlan.editor(menu), 11, null))
        assertEquals("image", p.next(n, menu, 1))
        val sources = editor() + InsertPlan.Node("$n:id/name", "내 파일")
        assertFalse(InsertPlan.editor(sources))
        assertTrue(session.accepts(InsertPlan.editor(sources), 12, null))
        assertEquals("myfiles", p.next(n, sources, 2))
        // Real editor-window changes remain rejected; document text is not a popup.
        val document = editor() + label("내 파일") + label("PDF")
        assertTrue(InsertPlan.editor(document))
        assertFalse(session.accepts(InsertPlan.editor(document), 13, "another-editor"))
    }
}
