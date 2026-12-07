package personal.notenaru

import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import java.net.NetworkInterface

private val generatedRelayName = Regex(
    "NoteNaru-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\\.(png|jpe?g|pdf)",
    RegexOption.IGNORE_CASE
)

// The relay's unique name still identifies the file for insertion. Do not expose
// that internal identifier as a document title or invent an original filename.
internal fun receivedFileLabel(name: String, kind: String): String =
    if (generatedRelayName.matches(name)) {
        if (kind == "pdf") "원본 PDF" else "사진"
    } else name

class MainActivity : ComponentActivity() {
    private fun wifiAddress(): String = runCatching {
        NetworkInterface.getNetworkInterfaces().toList().filter { it.name == "wlan0" && it.isUp }
            .flatMap { it.inetAddresses.toList() }.firstOrNull { it is java.net.Inet4Address && !it.isLoopbackAddress }?.hostAddress
    }.getOrNull() ?: "Wi-Fi를 연결하세요"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Bridge.initialize(this)
        setContent {
            val dark = isSystemInDarkTheme()
            val colors = if (dark) darkColorScheme(
                primary = Color(0xFFAFC2FF), onPrimary = Color(0xFF102A77),
                background = Color(0xFF12151D), surface = Color(0xFF12151D),
                surfaceVariant = Color(0xFF1C2230), onSurfaceVariant = Color(0xFFC1C7D5)
            ) else lightColorScheme(
                primary = Color(0xFF2D5BDB), onPrimary = Color.White,
                background = Color(0xFFF5F7FC), surface = Color(0xFFF5F7FC),
                surfaceVariant = Color.White, onSurfaceVariant = Color(0xFF525D72)
            )
            MaterialTheme(colorScheme = colors) {
                Surface(Modifier.fillMaxSize()) {
                    var privacyVisible by remember { mutableStateOf(false) }
                    var disclosureVisible by remember { mutableStateOf(false) }
                    val openSetup = { disclosureVisible = true }
                    if (disclosureVisible) AlertDialog(
                        onDismissRequest = { disclosureVisible = false },
                        title = { Text("접근성 사용 안내") },
                        text = { Text(getString(R.string.accessibility_disclosure), Modifier.verticalScroll(rememberScrollState())) },
                        confirmButton = { TextButton(onClick = {
                            // Only this affirmative action opens permission setup. Android's toggle remains manual.
                            disclosureVisible = false
                            startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                        }) { Text("동의하고 설정 열기") } },
                        dismissButton = { TextButton(onClick = { disclosureVisible = false }) { Text("취소") } }
                    )
                    if (privacyVisible) AlertDialog(
                        onDismissRequest = { privacyVisible = false },
                        title = { Text("개인정보 처리방침 · 초안") },
                        text = { Text(remember { assets.open("privacy-ko.txt").bufferedReader().use { it.readText() } }, Modifier.verticalScroll(rememberScrollState())) },
                        confirmButton = { TextButton(onClick = { privacyVisible = false }) { Text("닫기") } }
                    )
                    var address by remember { mutableStateOf("Wi-Fi를 연결하세요") }
                    var transfer by remember { mutableStateOf(Bridge.relay?.status()) }
                    var permission by remember { mutableStateOf(Bridge.connected) }
                    var pairing by remember { mutableStateOf(Bridge.relay?.pairingCode()) }
                    var recoveryError by remember { mutableStateOf("") }
                    LaunchedEffect(Unit) {
                        while (true) {
                            address = wifiAddress()
                            pairing = Bridge.relay?.pairingCode()
                            Bridge.relay?.setAccessibilityReady(Bridge.connected)
                            transfer = Bridge.relay?.status()
                            permission = Bridge.connected
                            delay(700)
                        }
                    }
                    val online = address != "Wi-Fi를 연결하세요" && Bridge.relay != null
                    val connection: @Composable () -> Unit = {
                        Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
                            Text("Mac과 연결", style = MaterialTheme.typography.titleLarge)
                            Text("같은 Wi-Fi에서 기기끼리 직접 전송합니다.", color = colors.onSurfaceVariant)
                            Text("Mac의 연결 설정에 8자리 코드를 입력하세요.")
                            pairing?.takeIf { it.active }?.let { code ->
                                SelectionContainer {
                                    Text(code.code.chunked(4).joinToString("  "),
                                        style = MaterialTheme.typography.headlineLarge,
                                        fontFamily = FontFamily.Monospace, color = colors.primary)
                                }
                                Text("${code.secondsRemaining / 60u}분 ${code.secondsRemaining % 60u}초 남음 · 연결하면 만료", style = MaterialTheme.typography.bodyMedium)
                            }
                            OutlinedButton(onClick = { pairing = Bridge.relay?.beginPairing() }, enabled = online) {
                                Text(if (pairing?.active == true) "연결 코드 새로 만들기" else "연결 코드 만들기")
                            }
                            HorizontalDivider()
                            Text("갤탭 주소", style = MaterialTheme.typography.labelLarge, color = colors.onSurfaceVariant)
                            SelectionContainer { Text(if (online) "$address:8733" else address, style = MaterialTheme.typography.bodyLarge) }
                            Text("처음 연결할 때 주소도 입력하세요. 다음부터는 저장된 연결을 사용합니다.", style = MaterialTheme.typography.bodyMedium, color = colors.onSurfaceVariant)
                        }
                    }
                    val receiver: @Composable () -> Unit = {
                        Column(verticalArrangement = Arrangement.spacedBy(20.dp)) {
                            Text(when { !online -> "Wi-Fi 연결을 확인해 주세요"; !permission -> "삽입 설정이 필요해요"; else -> "수신 준비됨" }, color = colors.primary, style = MaterialTheme.typography.titleMedium)
                            Text("맥의 자료를,\n쓰던 노트에.", style = MaterialTheme.typography.headlineLarge)
                            Text("Mac에서 보낸 자료는 삼성노트 편집 화면에서\n‘삽입’을 한 번 누르면 추가됩니다.", style = MaterialTheme.typography.bodyLarge)
                            if (permission) {
                                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                                    Text("삼성노트 삽입 기능 켜짐", style = MaterialTheme.typography.titleMedium)
                                    TextButton(onClick = openSetup) {
                                        Text("삽입 설정")
                                    }
                                }
                            } else Card(colors = CardDefaults.cardColors(containerColor = colors.surfaceVariant)) {
                                Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                                    Text("접근성 설정이 필요해요", style = MaterialTheme.typography.titleMedium)
                                    Text(getString(R.string.accessibility_disclosure))
                                    OutlinedButton(onClick = openSetup) {
                                        Text("삽입 기능 켜기")
                                    }
                                }
                            }
                            HorizontalDivider()
                            Text("받은 자료", style = MaterialTheme.typography.titleMedium)
                            val t = transfer
                            if (t == null) {
                                Text(Bridge.error.ifEmpty { "수신 기능을 시작하지 못했습니다. 앱을 다시 열어 주세요." }, color = colors.error)
                            } else if (t.id.isEmpty()) {
                                Text("아직 받은 자료가 없어요", style = MaterialTheme.typography.titleLarge)
                                Text("Mac에서 사진 한 장 또는 원본 PDF를 보내세요.", color = colors.onSurfaceVariant)
                            } else {
                                Text(receivedFileLabel(t.name, t.kind), style = MaterialTheme.typography.titleLarge)
                                Text(when (t.state) {
                                    "received", "preparing" -> "수신 완료 · 삽입 준비 중"
                                    "ready" -> "삽입 대기 · 삼성노트 편집 화면에서 삽입을 누르세요"
                                    "inserting" -> "삼성노트에 삽입 중"
                                    "returned_review_required" -> "노트로 돌아왔어요 · 실제 결과는 노트에서 확인하세요"
                                    "resolved" -> "전송을 해제했어요 · 다음 자료를 받을 수 있어요"
                                    else -> t.message
                                })
                                if (t.state in listOf("received", "ready", "failed_review_required", "interrupted_review_required")) {
                                    if (t.state in listOf("failed_review_required", "interrupted_review_required")) {
                                        Text("노트에서 결과를 확인한 뒤 전송을 해제하세요. 노트 내용을 되돌리는 기능은 아닙니다.", style = MaterialTheme.typography.bodyMedium, color = colors.onSurfaceVariant)
                                    }
                                    OutlinedButton(onClick = {
                                        runCatching { Bridge.relay?.resolve(t.id) }
                                            .onSuccess { recoveryError = "" }
                                            .onFailure { recoveryError = it.message.orEmpty() }
                                    }) { Text(if (t.state in listOf("received", "ready")) "대기 파일 취소" else "결과 확인 · 전송 해제") }
                                }
                            }
                            if (recoveryError.isNotEmpty()) Text(recoveryError, color = colors.error)
                            Text("사진은 현재 쪽에 추가합니다. PDF는 삼성노트 기본 가져오기 위치를 사용하며 배경 표시가 바뀔 수 있습니다.", style = MaterialTheme.typography.bodyMedium, color = colors.onSurfaceVariant)
                            Text("삽입 버튼이 없으면 삼성노트 편집 도구막대를 표시하세요.", style = MaterialTheme.typography.bodyMedium, color = colors.onSurfaceVariant)
                        }
                    }
                    BoxWithConstraints(Modifier.fillMaxSize().safeDrawingPadding()) {
                        val wide = maxWidth >= 840.dp
                        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(if (wide) 36.dp else 24.dp), verticalArrangement = Arrangement.spacedBy(32.dp)) {
                            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                Text("NoteNaru", style = MaterialTheme.typography.titleLarge, color = colors.primary)
                                TextButton(onClick = { privacyVisible = true }) { Text("개인정보 처리방침") }
                            }
                            if (wide) Row(horizontalArrangement = Arrangement.spacedBy(36.dp)) {
                                Box(Modifier.width(300.dp)) { connection() }
                                Box(Modifier.width(1.dp).heightIn(min = 520.dp)) { VerticalDivider() }
                                Box(Modifier.weight(1f)) { receiver() }
                            } else {
                                connection()
                                HorizontalDivider()
                                receiver()
                            }
                        }
                    }
                }
            }
        }
    }
}
