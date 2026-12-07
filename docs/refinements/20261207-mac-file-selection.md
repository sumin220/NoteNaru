# Mac 파일 선택과 Finder 드롭 대상

2026-12-07 · Mac 전송 화면의 동작 수정

## 문제와 변경

기존에는 동일한 전송 화면을 일반 창과 메뉴바의 팝업에 각각 표시했다. 메뉴바 팝업은 Finder로 전환하면 닫혀 파일을 끌어다 놓을 수 있는 지속적인 대상이 되지 못했다. 파일 선택도 화면과 분리된 모델에서 `NSOpenPanel.runModal()`로 실행했다. 일반 창에서는 대화상자가 열리는 것을 확인했지만, 사용자는 메뉴바에서 ‘다른 파일 선택’이 동작하지 않는다고 보고했다.

전송 화면을 하나의 SwiftUI `Window`에만 둔다. 메뉴바의 ‘전송 창 열기’, ‘파일 선택…’, ‘연결 설정…’은 이 창을 열거나 앞으로 가져온다. 같은 동작을 앱의 파일 메뉴에서도 제공하며 파일 선택은 ⌘O를 지원한다. 같은 전송 모델을 공유하므로 창을 다시 열 때 파일과 전송 상태를 새로 만들지 않는다.

파일 선택은 전송 창에 연결한 SwiftUI `fileImporter`로 표시한다. 동기 모달 루프를 없애고 정상 앱 창에서 시스템 시트를 제시한다. PNG·JPEG·PDF 한 개를 선택하는 기존 범위는 유지한다. 드롭 영역에는 Finder 안내와 드래그 진입 시 테두리를 표시한다. 파일 선택이나 드롭이 전송을 자동 시작하지 않는다.

## 확인 범위

- Mac 앱 빌드와 ad-hoc 서명 검사를 통과했다.
- 실제 앱에서 파일 선택 시 전송 창에 연결된 시스템 시트를 확인하고 사진 선택 → ‘다른 파일 선택…’ → 원본 PDF 교체와 미리보기를 확인했다.
- 앱의 파일 메뉴에서 ‘전송 창 열기’와 ‘파일 선택…’, ⌘O, 선택 취소 뒤 다시 선택하는 동작을 확인했다. 메뉴 진입점은 전송 창과 파일 선택을 여는 같은 뷰를 재사용하며, 창을 여는 동작에서 기존 PDF 선택이 유지됐다.
- PNG·PDF 파일 URL을 `NSItemProvider`에서 읽는 경로를 별도로 확인했다. 이는 실제 Finder에서 두 앱 사이로 드래그한 사용자 시험과 구분한다.
- 사용자가 기준 버전 `1ec48c4`에서 ‘드래그도 잘 된다’고 확인했다. 이는 이후 디자인 수정본에서 새로 실행한 드래그 시험과는 구분한다.
- 전송 상태 모델, 정상·손상·미지원 입력 파일, 문서 계약·링크 검사를 통과했다.

전송 프로토콜, Android 삽입 서비스와 연결 키 저장 정책은 이 변경에 포함하지 않는다. 이 Mac 창 수정의 검사를 삼성노트 삽입 시나리오의 새 실기기 시험으로 표시하지 않는다.

## 구현 참고

- [Apple Window](https://developer.apple.com/documentation/swiftui/window): 식별자로 창을 다시 열고 기존 창을 앞으로 가져오는 동작.
- [Apple fileImporter](https://developer.apple.com/documentation/swiftui/view/fileimporter(ispresented:allowedcontenttypes:oncompletion:)): 뷰에 연결한 시스템 파일 선택.
- [Apple MenuBarExtra](https://developer.apple.com/documentation/swiftui/menubarextra): 메뉴바 진입점과 팝업 형태의 window 스타일.
