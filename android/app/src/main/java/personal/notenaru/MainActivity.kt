package personal.notenaru

import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import java.net.NetworkInterface

class MainActivity : ComponentActivity() {
    private fun wifiAddress(): String = runCatching {
        NetworkInterface.getNetworkInterfaces().toList().filter { it.name == "wlan0" && it.isUp }
            .flatMap { it.inetAddresses.toList() }.firstOrNull { it is java.net.Inet4Address && !it.isLoopbackAddress }?.hostAddress
    }.getOrNull() ?: "Wi-Fi를 연결하세요"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Bridge.initialize(this)
        setContent {
            MaterialTheme(colorScheme = if (isSystemInDarkTheme()) darkColorScheme() else lightColorScheme()) {
                Surface(Modifier.fillMaxSize()) {
                    var address by remember { mutableStateOf("Wi-Fi를 연결하세요") }
                    var transfer by remember { mutableStateOf(Bridge.relay?.status()) }
                    var state by remember { mutableStateOf("연결 대기") }
                    var permission by remember { mutableStateOf(Bridge.connected) }
                    var pairing by remember { mutableStateOf(Bridge.relay?.pairingCode()) }
                    LaunchedEffect(Unit) { while (true) { address = wifiAddress(); pairing = Bridge.relay?.pairingCode(); transfer = Bridge.relay?.status(); Bridge.relay?.setAccessibilityReady(Bridge.connected); state = Bridge.relay?.status()?.let { if (it.id.isEmpty()) "연결 대기 · Mac에서 파일을 보내세요" else "${it.name}\n${it.message}" } ?: Bridge.error; permission = Bridge.connected; delay(700) } }
                    Column(Modifier.padding(32.dp).widthIn(max = 640.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
                        Text("NoteNaru", style = MaterialTheme.typography.headlineLarge)
                        Text("맥의 자료를, 쓰던 노트에.", style = MaterialTheme.typography.titleMedium)
                        Card { Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                            Text("SM-X510 · 같은 Wi-Fi", style = MaterialTheme.typography.titleMedium)
                            SelectionContainer { Text(if (address == "Wi-Fi를 연결하세요") address else "$address:8733") }
                            Text("Mac에 주소와 8자리 연결 코드를 한 번 입력하세요. 다음부터는 저장된 연결을 사용합니다.")
                            Button(onClick = { pairing = Bridge.relay?.beginPairing() }) { Text(if (pairing?.active == true) "연결 코드 새로 만들기" else "연결 코드 만들기") }
                            pairing?.takeIf { it.active }?.let { code ->
                                SelectionContainer { Text(code.code, style = MaterialTheme.typography.headlineMedium, fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace) }
                                Text("${code.secondsRemaining / 60u}분 ${code.secondsRemaining % 60u}초 남음 · 한 번 연결하면 만료", style = MaterialTheme.typography.bodySmall)
                            }
                        } }
                        Card { Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                            Text(if (permission) "삽입 권한 연결됨" else "삽입 권한 설정 필요", style = MaterialTheme.typography.titleMedium)
                            Text("받은 자료는 삼성노트 편집 화면의 ‘삽입’을 한 번 누르면 추가됩니다. 삽입 메뉴와 받은 파일만 자동으로 선택하며 예상하지 못한 화면에서는 중단합니다.")
                            Button(onClick = { startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)) }) { Text("접근성 설정 열기") }
                            Text("설치한 앱 → NoteNaru 삽입 → 사용. 삼성노트로 돌아와 쓰던 시험 노트를 열어 두세요.", style = MaterialTheme.typography.bodySmall)
                        } }
                        androidx.compose.animation.AnimatedContent(targetState = state, label = "transfer state") { message -> Text(message, style = MaterialTheme.typography.bodyLarge) }
                        transfer?.let { t ->
                            if (t.state in listOf("received", "ready", "failed_review_required", "interrupted_review_required", "returned_review_required")) {
                                Text("오류 복구: 삽입을 시도했다면 실제 노트 결과를 먼저 확인하세요. 해제는 노트 내용을 되돌리지 않습니다.", style = MaterialTheme.typography.bodySmall)
                                OutlinedButton(onClick = { runCatching { Bridge.relay?.resolve(t.id) }.onFailure { state = it.message.orEmpty() } }) { Text("결과 확인 · 전송 해제") }
                            }
                        }
                        Text(if (permission) "삽입 버튼이 없으면 삼성노트 편집 도구막대를 표시하세요. 무제 노트도 지원합니다." else "접근성 권한을 켜면 받은 파일 준비를 계속합니다.", style = MaterialTheme.typography.bodyLarge)
                        Text("PDF는 삼성노트의 기본 가져오기 위치를 사용하며 배경 표시가 바뀔 수 있습니다. 기존 내용의 삭제·재작성은 허용하지 않습니다.", style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
        }
    }
}
