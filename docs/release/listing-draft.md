# Google Play listing — DRAFT, not submitted

App name: NoteNaru

Short description (Korean): Mac의 사진과 PDF를 같은 Wi-Fi로 보내 쓰던 삼성노트에 삽입하세요.

Full description draft:

Mac의 자료를 쓰던 삼성노트에 추가하세요. Mac 동반 앱에서 PNG·JPEG 사진 또는 원본 PDF를 선택해 같은 Wi-Fi의 갤럭시 탭으로 전송합니다. 탭에서 받은 자료가 준비되면 삼성노트 편집 화면의 ‘삽입’을 한 번 누르세요. 사진은 현재 쪽에 자유 이동 방식으로, PDF는 삼성노트 기본 가져오기 경로(현재 확인한 동작은 문서 끝 추가)로 전달합니다. PDF는 배경 표시가 바뀔 수 있습니다.

Mac 동반 앱과 삼성노트가 반드시 필요합니다. 접근성 API로 화면·창·노트 제목·컨트롤·파일명을 읽고, 사용자의 삽입 요청 뒤 정해진 메뉴 조작을 수행합니다. 앱 내 안내에 동의한 뒤 직접 접근성 서비스를 켜야 합니다. 장애 지원 도구가 아닙니다. 예상하지 못한 화면·노트 변경에서 중단하며 결과가 불확실하면 자동 재시도하지 않습니다. 같은 Wi-Fi의 연결된 기기끼리 암호화 통신하며 받은 파일은 기기와 다운로드/NoteNaru에 남습니다. 전송 해제는 파일 삭제가 아닙니다.

현재 실기기 확인 환경은 Galaxy Tab S9 FE SM-X510 / Android 16 / 삼성노트 4.4.46.23입니다. 다른 모델·버전의 호환성을 보장하지 않습니다. Mac은 Apple Silicon / macOS 14 이상을 빌드 대상으로 합니다. Samsung과 제휴한 공식 앱이 아닙니다.

## Pending Console fields

- Public support email: `sonsumin00@gmail.com` (owner confirmed for publication). Public publisher identity: PENDING.
- Hosted privacy-policy URL and companion download/support URL: PENDING. Repository is source, not a promised signed companion installer.
- Download price: FREE (owner confirmed); not yet configured in Console. A free app cannot later become a paid-download app under the same listing. Category, countries, target audience and content rating: PENDING publisher decisions/Console questionnaire. See [Google pricing guidance](https://support.google.com/googleplay/android-developer/answer/6334373).
- Data Safety, accessibility declaration + demonstration video, app access instructions, ads/content declarations: DRAFT / PENDING Console review.
- Package `personal.notenaru`, version 1 / 0.1.0, arm64 Android 10+ target 36. Do not migrate package for testing or to avoid signing conflict.
- `assets/icon-512.png`, `assets/feature-1024x500.png`: original code-native brand graphics, no success badges. Screenshots are real emulator UI, with provenance in assets/README.md. Tablet-specific screenshot set / final device coverage remain pending.
