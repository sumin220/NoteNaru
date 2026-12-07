# NoteNaru

**맥에서 보내고, 쓰던 삼성노트에 붙이세요.**

Send photos and original PDFs from your Mac to the Samsung Notes document you are writing in.

[![MIT License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

NoteNaru는 Mac과 갤럭시 탭을 연결하는 오픈소스 앱입니다. 자료를 클라우드에 올리고 탭에서 다시 찾는 대신, 같은 Wi-Fi로 보내고 삼성노트 위의 **삽입 버튼을 한 번** 누릅니다.

```text
Mac에서 파일 선택 → Wi-Fi 전송 → 탭에서 삽입 한 번 → 쓰던 노트에 추가
```

현재는 **개인용 MVP / 개발 중**입니다. 전체 화면 디자인은 다듬는 중이며 앱스토어 등록이나 설치용 바이너리 릴리스는 아직 하지 않았습니다. Samsung과 제휴한 공식 앱이 아닙니다.

맥에는 메뉴바에서 여는 전송 창과 파일 미리보기, 갤탭에는 가로 두 단의 연결·수신 화면을 적용했습니다. 시스템의 밝음·어두움 설정을 따릅니다. [네이티브 디자인과 확인 범위](docs/refinements/20261207-native-design.md)를 참고하세요.

## 할 수 있는 일

- **사진:** PNG·JPEG를 삽입 직전에 보고 있던 노트 쪽에 추가합니다.
- **원본 PDF:** 이미지로 변환하지 않고 삼성노트의 기본 PDF 가져오기에 전달합니다. 현재 확인한 경로는 문서 맨 뒤 추가입니다.
- **쓰던 노트 유지:** 받은 파일이나 대상 노트를 사용자가 다시 선택하지 않도록 기본 삽입 메뉴를 자동으로 진행합니다.
- **8자리 연결:** PIN처럼 나뉜 입력칸으로 처음 한 번 연결합니다. 대문자 변환·붙여넣기·백스페이스를 지원합니다.
- **로컬 전송:** 계정이나 외부 중계 서버 없이 두 기기가 직접 통신합니다.

## 처음 연결하기

1. Mac과 탭을 같은 Wi-Fi에 연결하고 두 앱을 실행합니다.
2. 탭의 안내를 읽고 접근성 설정에서 **NoteNaru 삽입**을 켭니다.
3. 탭에서 **연결 코드 만들기**를 누릅니다.
4. Mac의 **연결 설정**에 탭에 표시된 주소와 8자리 코드를 입력합니다.
5. 탭에서 자료를 넣을 기존 삼성노트를 편집 상태로 열어 둡니다.

연결 코드는 5분 동안 유효하고 성공하면 소모됩니다. 내부 전송 키는 앱이 교환·저장하므로 64자리 키를 직접 입력하지 않습니다. 같은 탭의 IP만 바뀌면 Mac에서 주소만 갱신할 수 있습니다.

## 자료 보내기

Mac 메뉴바의 NoteNaru에서 **전송 창 열기** 또는 **파일 선택…**을 누릅니다. 전송 창은 Finder로 전환해도 닫히지 않으므로 사진·PDF를 끌어다 놓을 수 있습니다. 창의 **파일 선택… / 다른 파일 선택…**으로 골라도 됩니다. **태블릿으로 보내기**를 누르고, 준비가 끝나면 탭의 **사진 삽입 / PDF 삽입**을 한 번 누릅니다.

파일 선택 화면이 내부 절차로 잠시 보일 수 있습니다. 예상하지 못한 화면이나 노트 변경을 감지하면 중단합니다. 결과가 불확실한 삽입을 자동 재실행하지 않습니다. Mac의 ‘같은 노트로 돌아왔습니다’는 실제 표시 완료를 자동 보증하는 메시지가 아닙니다.

일상 사용에는 USB·ADB·개발자 모드가 필요하지 않습니다. 개발 빌드 설치와 실기기 진단에는 사용할 수 있습니다.

## 현재 범위와 제약

| 항목 | 현재 상태 |
| --- | --- |
| Mac | Apple Silicon, macOS 14 이상을 빌드 대상으로 사용 |
| Android | arm64, Android 10 이상을 빌드 대상으로 사용 |
| 실기기 확인 | Galaxy Tab S9 FE Wi-Fi SM-X510, Android 16, 삼성노트 4.4.46.23 |
| 파일 | PNG, JPEG, 잠기지 않은 원본 PDF. 활성 파일 한 개씩 |
| PDF 위치 | 기본 가져오기 경로의 문서 끝 추가. 현재 쪽 뒤 위치 선택은 미보장 |
| PDF 표시 | 삼성노트의 배경·색상 처리에 따라 기존 필기 가독성이 달라질 수 있음 |
| 배포 | 소스 공개. 로컬 배포 후보 서명·검사를 준비했으며 계정 인증·테스트 자격·심사·배포는 미완료 |

다른 기기·삼성노트 버전·화면 상태의 호환성을 아직 보장하지 않습니다. 전체 파일을 메모리에 올리는 전송 방식이므로 대용량 지원을 보장하지 않습니다. HEIC 변환, 여러 파일 일괄 처리, 자동 기기 발견과 완전 자동 삽입은 후속 범위입니다.

실제 확인 사실과 아직 남은 항목은 [검증 범위](docs/VALIDATION.md)에 구분해 두었습니다. 우선 시험 노트로 확인해 주세요.

## 보안과 개인정보

파일과 상태는 AES-256-GCM으로 인증 암호화하고 SHA-256으로 원본 무결성을 검사합니다. 짧은 연결 코드를 전송 키로 직접 쓰지 않고 SPAKE2로 인증한 채널을 통해 내부 키를 교환합니다. Mac은 Keychain, 탭은 백업을 끈 앱 전용 저장소를 사용합니다.

접근성 서비스는 삼성노트의 삽입 메뉴와 수신 파일 선택에 사용합니다. 노트 데이터베이스를 직접 수정하지 않습니다. 프로토콜과 앱 전체의 독립 보안 감사는 아직 받지 않았습니다. 자세한 경계와 취약점 제보 방법은 [SECURITY.md](SECURITY.md), 구현은 [TRD](docs/TRD.md)를 참고하세요.

개인 노트, 기기 화면·시리얼, 원시 로그, 연결 키, 서명키와 로컬 빌드 산출물은 이 저장소에 포함하지 않습니다.

## 소스에서 빌드하기

전체 앱 빌드는 Mac에서 진행합니다. 먼저 다음 도구가 필요합니다.

- 전체 Xcode와 macOS SDK
- Java 17
- Android SDK 36, Build Tools 35.0.0, NDK 27.1.12297006
- Python 3, curl, unzip

```sh
git clone https://github.com/sumin220/NoteNaru.git
cd NoteNaru
bash scripts/bootstrap.sh
make build
make test
```

`bootstrap.sh`는 공식 배포처에서 프로젝트 내부 `.tools/`에 Rust와 Gradle 8.11.1을 준비하며 Gradle 다운로드 체크섬을 검사합니다. Android SDK 경로는 기본적으로 `$HOME/Library/Android/sdk`입니다. 필요한 SDK 패키지는 Android Studio의 SDK Manager에서 설치합니다.

생성되는 파일:

- Mac: `macos/build/NoteNaru.app` — 개인용 ad-hoc 서명
- Android: `android/app/build/outputs/apk/debug/app-debug.apk` — 개발용 APK

다른 플랫폼에서 Rust 코어만 검사하려면 Rust 설치 후 `cargo test --locked --workspace`를 실행할 수 있습니다. GitHub Actions도 Rust 코어 검사만 수행하며 실제 삼성노트 호환성까지 검증하지는 않습니다.

## 구조

| 디렉터리 | 역할 |
| --- | --- |
| `core/` | Rust 전송·인증 암호화·페어링·영속 대기열 |
| `macos/` | SwiftUI / AppKit 전송 앱과 메뉴바 |
| `android/` | Kotlin / Compose 수신 앱과 접근성 삽입 서비스 |
| `scripts/` | UniFFI 생성, 빌드와 호스트 검사 |
| `fixtures/` | 직접 만든 공개 시험 이미지·PDF |
| `docs/` | PRD, TRD, Seed와 추가 요구 기록 |

UniFFI가 Swift/Kotlin 바인딩을 생성합니다. 생성 코드와 네이티브 바이너리는 저장소에 넣지 않으며 `build.sh`에서 준비합니다.

## 기여와 라이선스

문제 제보와 PR을 환영합니다. 시험 노트와 합성 파일로 재현하고 실제 수행한 검사를 적어 주세요. [기여 안내](CONTRIBUTING.md)를 참고하세요.

NoteNaru의 원본 코드는 [MIT License](LICENSE)로 공개합니다. 의존성은 각자의 라이선스를 따릅니다. [서드파티 고지](THIRD_PARTY_NOTICES.md)에 주요 구성 요소와 문서 참고 프로젝트를 기록했습니다.

README의 소개·시작 방법·호환 범위·기여 안내 구성은 [LocalSend](https://github.com/localsend/localsend)와 [Syncthing](https://github.com/syncthing/syncthing)의 문서를 참고했습니다. 두 프로젝트와 독립적인 구현입니다.

## Google Play 배포 준비

[로컬 릴리스 절차와 남은 조건](docs/release/README.md)을 참고하세요. 별도 업로드 키로 AAB를 만들고 16 KB ELF·APK 정렬을 검사합니다. 아직 업로드·승인·공개 배포하지 않았습니다. 새 개인 계정은 실제 사용자 12명의 연속 14일 비공개 테스트 후 프로덕션 접근을 신청해야 하며 공개 테스트로 우회할 수 없습니다. 무료 배포와 지원 이메일은 확정했으며, 개인정보·스토어 정보는 게시자/호스팅 확정 전 초안입니다.
