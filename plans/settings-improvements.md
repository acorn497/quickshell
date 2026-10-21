# Settings 패널 개선안 (2026-10-19)

대상: `components/Settings.qml` + `Settings*Page.qml` 6개 + `SettingsInputProfiles.qml` (총 약 5,200줄).
원칙: 밀도는 유지한다 — 항목을 지우지 않고 바꿔 끼운다. UI 문자열은 영어만 쓴다.

## 진행 상황 (2026-10-19)
- **P0-1 → 기능째 삭제.** 처음 적은 "기능은 동작 중"은 틀렸다: `WeatherService.videoSource()`를 부르는 곳이 없었다. 설정·저장·`assets/weather-video/`까지 전부 지웠다.
- **P0-2 → UI Style을 실제 설정으로.** Classic(불투명 패널) / Liquid(반투명 + 블러, 기본값). Glass는 삭제. Classic은 `AppTheme.backgroundLevelAColor`의 알파만 1로 올리고 블러 규칙은 건드리지 않는다. 잠금 화면은 항상 Liquid.
- **P3 완료.** `components/Preferences.qml`이 settings.json을 소유하고, Settings가 직접 읽고 쓴다. 행마다 되돌리기 버튼(22개, `SettingsResetButton`)과 전체 검색(`SettingsSearch`, Ctrl+F)을 추가했다.
- **P1 완료.** 탭 7개(Appearance / Wallpaper / Workspace / Input / Motion / Lock & Privacy / System). 섹션 "Mode"→"Theme", 행 "Theme"→"Palette". 헤더가 "Settings · <탭>"을 보여 준다. Esc로 닫기(포커스된 입력칸이 먼저 소비), Ctrl+Tab / Ctrl+Shift+Tab, Ctrl+1~7. 저장된 탭 번호는 `settingsTabLayoutVersion` 2로 옮겨진다.
- **P2 완료.** `SettingsRow` / `SettingsSegmented` / `SettingsSliderRow`(+`SettingsSliderTrack`)와 `Tokens.settings*`. 알약 폭은 글자 폭에서 계산하고 옵션 모델의 `width`는 지웠다. 줄 바꿈하는 선택 그리드·색상 편집기·창 가림막 편집기는 자체 레이아웃으로 남겼다.
- 남은 것: P0-3(탭을 문자열 키로, `settings open <tab>` IPC).

---

## P0 — 고장/누락

### 1. 날씨 배경 영상 설정에 UI가 없다
- 기능은 동작 중이다: `WeatherService.videoSource()`가 `weatherVideoEnabled/Modes/Paths`를 읽고, `shell.qml`이 저장·복원한다.
- 그런데 Settings의 "Weather Video" 카드는 e391c69(2026-09-21, 사이드바 탭 제거)에서 같이 지워졌다. 지금은 `settings.json`을 직접 고치지 않으면 바꿀 수 없다.
- `Settings.qml`에는 그 UI용 코드가 그대로 남아 있다: 시그널 3개, `weatherVideoOptions`/`weatherVideoRows`, `weatherVideoModeFor()` 등 함수 6개, `expandedWeatherVideoKind`(+ `settingsStateChanged`로 shell까지 왕복).
- **제안**: Wallpaper 탭에 "Weather Background" 카드를 다시 넣는다. 켜기/끄기 + 날씨 7종 행(Default / Custom, 경로 표시). 행을 펼쳤을 때만 미리보기 영상을 띄운다(지금 남아 있는 `expandedWeatherVideoKind` 로직 재사용).

### 2. "UI Style — Preview only"는 아무것도 하지 않는다
- Appearance 첫 행. Glass/Liquid/Classic 중 `selected: true`가 Liquid에 하드코딩돼 있고 클릭 핸들러가 없다.
- **제안**: 이 행을 빼고 그 자리를 1번 또는 4번에서 옮겨 오는 Blur 행으로 채운다.

### 3. 탭이 위치 인덱스(0~5)로 식별된다
- `sourceComponent`가 5단 중첩 삼항식, `clamp(tab, 0, 5)`가 shell.qml 세 곳, 페이지마다 `visible: selectedSettingsTab === N`(Loader가 이미 교체하므로 불필요)이 7곳 있다.
- 이미 한 번 탈이 났다: 사이드바 탭 제거 때 `shell.qml:693-704`에 저장된 인덱스를 밀어 주는 마이그레이션(`settingsTabLayoutVersion`)이 생겼다.
- 탭을 고르는 IPC가 없어서 특정 탭 검증·스크린샷이 자동화되지 않는다.
- **제안**:
  - 탭 테이블 하나(`key`, `icon`, `label`, `component`)로 레일·Loader·저장을 모두 구동한다. 저장 값은 문자열 키(`"appearance"` …). 옛 숫자 값은 한 번만 키로 변환.
  - 페이지 루트의 `visible: selectedSettingsTab === N` 제거.
  - `IpcHandler { target: "settings" }`에 `open(tab)` 추가 → 컨트롤 센터 등에서 딥링크로도 쓸 수 있다(예: 배터리 카드 → System › Performance Mode).

---

## P1 — 정보 구조

### 4. 탭 재편
지금 System 탭(1,011줄)이 커서·전원·잠금·스타트업·프라이버시·입력 프로필을 다 들고 있고, 커서 설정은 System(Cursor Size)과 Compositor(No Cursor Warps)로 갈라져 있다. Compositor 탭의 "Motion"과 "Timing"은 사실 같은 주제다.

| 탭 | 내용 | 출처 |
|---|---|---|
| Appearance | Mode, Theme, Accent, **Blur** | Blur ← Compositor |
| Wallpaper | 덱, **Transition**, **Weather Background** | Transition ← Appearance, 날씨 ← 복구 |
| Workspace | Overview, Launcher | 그대로 |
| Input | Shortcuts, **Pointer & Touchpad**, **Cursor**(크기 + No Warps) | Keyboard 탭 개명, ← System/Compositor |
| Motion | Animation Speed + Expand/Collapse + Entrance (섹션 하나) | Compositor 탭 개명 |
| Lock & Privacy | Auto Lock, Lid Close, Proximity Lock, Privacy Mode, Window Covers | ← System |
| System | Performance Mode, Login Splash | 남은 것 |

탭 7개. 레일 높이는 충분하다(640px 창에 36px 타일 7개 + 간격).

### 5. 같은 이름이 겹친다
- Appearance의 섹션 제목 "Mode" 안에 "Mode" 행(Dark/Dim/Light/Auto)이 있다. → 섹션 제목을 "Theme"으로, 기존 "Theme" 행(Initial/Current)은 "Palette"로.

### 6. 지금 어느 탭인지 헤더가 말해 주지 않는다
- 레일은 아이콘만 있고 이름은 hover 툴팁뿐인데, 헤더는 항상 "Settings"다. → 헤더에 현재 탭 이름을 표시("Settings · Lock & Privacy" 또는 탭 이름만).

### 7. 키보드로 조작할 수 없다
- Esc로 닫히지 않는다(바깥 클릭, X, 단축키만). 탭 이동 키도 없다.
- **제안**: Esc 닫기(단, 텍스트 필드·키 캡처 중에는 그 필드가 먼저 소비 — Keybindings 페이지의 캡처 필드가 이미 Esc를 쓴다), Ctrl+Tab / Ctrl+Shift+Tab, Ctrl+1~7.

---

## P2 — 코드 구조 (기능 변화 없음)

### 8. 행 레이아웃이 30번 손으로 복제돼 있다
- `SettingsCard { Row { SvgIcon; Text { width: 140 }; 스페이서; Repeater { PillButton } } }` 패턴이 페이지 전체에 30회.
- 스페이서 9개가 `parent.width - Tokens.iconSmall - 140 - 56 - 52 - 58 - 56 - Tokens.space3 * 6`처럼 **옵션 모델의 하드코딩 폭을 손으로 더한다.** 옵션 하나를 추가하거나 라벨을 바꾸면 조용히 레이아웃이 어긋난다. 옵션 모델마다 `"width": 72` 같은 값이 박혀 있는 이유도 이것이다.
- **제안** — 공용 컴포넌트 3개:
  - `SettingsRow` — icon, title, subtitle, 오른쪽 슬롯(`default property`). 스페이서 대신 `RowLayout` + `Layout.fillWidth`.
  - `SettingsSegmented` — `options`, `current`, `selected(value)`. 필 폭은 텍스트 implicitWidth + 패딩. 모델에서 `width` 필드 제거.
  - `SettingsSliderRow` — pending 값 / 드래그 / 릴리스 시 commit. 지금 Blur·Cursor Size·Expand/Collapse·Entrance가 `setXFromPosition` + `commitX` 쌍을 각자 갖고 있다(12곳).

### 9. 토큰 규칙 위반
- 카드 높이 54, 좌우 여백 18, 라벨 폭 140, `railWidth` 48, `headerHeight` 50, `contentTopMargin` 72, 레일 아이콘 19 / 타일 폭 36 등. → `Tokens.settingsRowHeight` 등으로 올린다. 8번을 하면 대부분 컴포넌트 한 곳으로 모인다.

### 10. 죽은 코드 정리
- 1번을 하지 않는다면 날씨 영상 관련 코드 전부, 2번 이후 `uiStyleOptions`, 그리고 `accentOptions`의 `"selected"` 필드(실제 선택은 `dynamicAccentMode`로 판정).

---

## P3 — 나중에 (선택)

- **값 소유권 이동**: 지금 Settings는 값마다 `property` + `on…Selected` 시그널을 갖고, shell.qml이 30개 핸들러로 받아서 저장한다(그리고 `on<Prop>Changed: queueSavePreferences()` 누락이 이미 한 번 버그를 냈다). `Preferences` 싱글턴이 값·기본값·저장을 소유하고 Settings가 직접 바인딩하면 새 설정 하나에 손댈 곳이 4곳 → 1곳.
- **기본값으로 되돌리기**: 값이 기본값과 다른 행에만 작은 ↺ 버튼. `Preferences`가 기본값을 알면 공짜로 따라온다.
- **설정 검색**: Keyboard 탭의 필터를 전체 설정으로 확장. 탭이 7개가 되면 의미가 생긴다.

---

## 권장 순서

1. P0-3 (탭 키 + IPC) — 이후 작업 전부의 검증이 쉬워진다.
2. P2-8/9 (공용 컴포넌트) — 4번 재편이 "컴포넌트를 옮기는 일"로 줄어든다.
3. P0-1/2 + P1-4/5/6 (재편, 날씨 카드 복구, UI Style 교체).
4. P1-7 (키보드).
5. P3는 필요해질 때.

검증: 저장 묶음마다 `quickshell ipc call lock status` = unlocked 확인 → 리로드 로그. 3번 이후로는 `quickshell ipc call settings open <tab>`으로 탭별 확인 가능.
