# Quickshell 작업 지시서
3
이 디렉토리는 Hyprland 위에서 돌아가는 커스텀 데스크톱 셸(Quickshell QML)이다.
작업 전 반드시 이 문서를 숙지할 것. (최종 갱신: 2026-09-14) 

## 구조

- `shell.qml` — 루트. 테마 색상/폰트를 각 컴포넌트에 바인딩으로 내려주고, 글로벌 단축키(`GlobalShortcut`)와 컴포넌트를 배선한다.
- `components/` — 개별 UI. 주요 파일:
  - `Tokens.qml` — 디자인 토큰 (간격 `space*`, 지속시간 `dur*`, 이징 `ease*`, 반경 `radius*`, 폰트 크기/두께). **매직 넘버 대신 항상 토큰 사용.**
  - `LockScreen.qml` — 세션 잠금 (ext-session-lock + PAM). ⚠️ 아래 "위험 구역" 참조.
  - `CenterBar.qml` / `ControlCenter.qml` — 상단 바 + 그 확장형 컨트롤 센터. 대시보드(Overview)와 알림/Wi-Fi/블루투스/볼륨 4개 탭을 한 팝업 안에서 전환한다 (2026-09-17, 아래 "컨트롤 센터 탭 통합" 참조). 탭 콘텐츠는 `components/controlcenter/`.
  - `WorkspaceCamera.qml` — 전체 화면 워크스페이스 오버뷰와 창 운반 UI.
  - `WorkspaceController.qml` — 워크스페이스/창 데이터, 드롭 계획, 이동·스왑 실행을 소유한다.
  - `PowerStrip.qml` — 전원 메뉴. 별도 오버레이가 아니라 `CenterBar`가 변형되는 상태 중 하나다 (2026-10-13, 아래 "전원 메뉴 = 바 변형" 참조).
  - `PolkitService.qml` / `PolkitPrompt.qml` — polkit 인증 에이전트와 그 프롬프트(역시 바 변형). `PrivacyService.qml` — 마이크/카메라/화면 공유 사용 감지.
  - `Settings.qml` — 팝업/패널류.
  - `LiveWindowPreview.qml` — 창 미리보기 타일 (드래그 지원). 수정 전 사용처 grep.
- `splash/shell.qml` — 로그인 스플래시. 본 셸과 **별개의 Quickshell 설정**이라 `components/`를 import하지 않는다(빨리 떠야 함). `~/.config/hypr/configuration/autostart.lua`의 `hyprland.start`에서만 실행되고, 단계는 session(스플래시 시작), shell(ExecStartPost가 `quickshell.service.d/splash-stage.conf` drop-in에서 `scripts/splash-stage.sh`를 호출해 스플래시 IPC가 생길 때까지 재시도), wallpaper-service/wallpaper(배경화면 스크립트), colors(셸이 액센트 샘플링을 최대 2초 기다린 뒤 보고) 순이다. 본 셸의 `releaseSplash()`(배경화면 적용 및 색 샘플링 대기 직후)가 `quickshell ipc -p <shellDir>/splash call splash finish`로 내린다. 신호가 없어도 `maxCoverTime` 뒤 스스로 종료. `mapColor`(검정)는 Hyprland `misc.background_color`와 같아야 하고, 스플래시는 검정에서 `backdropColor`(#111111)로 페이드인한다(그리터→세션 사이 검은 공백과 맞추기 위해). 네임스페이스 `quickshell-splash`에는 `window-rules.lua`의 `no_anim` 규칙이 걸려 있다. 미리보기: Settings → System → Startup → Preview (`previewSplash()`). Settings는 xdg 팝업이라 Hyprland가 모든 레이어(스플래시의 Overlay 포함)보다 위에 그린다 — 그래서 스플래시가 화면을 덮으면(스크립트가 `covering` 출력) Settings를 닫고, 스플래시 프로세스가 끝나면 다시 연다. 화면 구성(배경·로고·스피너·상태 문구)은 `splash/SplashCover.qml`에 있고 본 셸의 `SessionOutro`도 이것을 쓴다(아래 "세션 종료 아웃트로") — 이 파일은 `QtQuick`/`QtQuick.Shapes`만 import할 것.
- Hyprland 설정: `~/.config/hypr/hyprland.lua` + `~/.config/hypr/configuration/*.lua`. **네이티브 Lua 파서** 사용 (전역 `hl`). 블러 레이어룰은 `window-rules.lua`, 애니메이션은 `look-and-feel.lua`.

## 환경 특이사항 (실측 검증됨 — 재조사 불필요)

- `hyprctl keyword`는 **동작하지 않음** ("keyword can't work with non-legacy parsers"). 런타임 실험은 `hyprctl eval '<lua>'`, 디스패치는 `hl.dsp.*` DSL 경유:
  `hyprctl dispatch "hl.dsp.window.move({ workspace = 3, window = \"address:0x...\" })"`
- Quickshell은 저장 시 라이브 리로드. 로그: `/run/user/1001/quickshell/by-id/*/log.log`.
  저장마다 `Reloading configuration...` → `Configuration Loaded` 쌍과 QML 에러 부재를 확인할 것.
  여러 파일을 스크립트로 연달아 쓰면 리로드가 쓰는 도중에 시작돼 건드리지도 않은 타입에서 `X is not a type`으로 실패하고, 나머지 쓰기는 리로드를 다시 일으키지 않는다(2026-10-13). 이전 세대가 계속 돌고 있으니 내용을 실제로 바꿔 한 번 더 리로드하면 된다. **`touch`나 같은 내용 덮어쓰기로는 리로드되지 않는다** (0.3.2 실측 2026-10-19: 끝에 주석 한 줄을 붙였다 지우면 리로드 두 번).
- UI 토글 테스트 (실제 키바인드와 동일 경로):
  `hyprctl eval 'hl.dispatch(hl.dsp.global("quickshell:workspace-manager"))'`
  (`settings`, `control-center` 등도 동일 패턴. `shell.qml`에서 이름 확인.)
  팝업이 열려 있는 동안은 `HyprlandFocusGrab`이 키보드를 독점해 **사용자가 자기 터미널에 치는 키까지 팝업이 먹는다.** 한 번에 ~1.5초만 열고 즉시 닫을 것 — 수 초짜리 캡처 루프 금지.
  ⚠️ **`power-launchpad`는 이 목록에서 제외** — 아래 "위험 구역" 5번 참조.
- 포인터 드래그/키 타이핑은 자동화 수단이 없음 — 해당 플로우는 코드 리뷰로 검증하고 사용자 육안 확인으로 넘길 것.
  **hover만은 자동화할 수 있다** (실측 2026-10-13): `hyprctl dispatch "hl.dsp.cursor.move({ x = X, y = Y })"`로 옮긴 뒤 `/dev/uinput`(사용자 ACL로 쓰기 가능)에 만든 가상 포인터로 `REL_X`/`REL_Y`를 1px 보내면 Qt에 hover가 들어간다(워프만으로는 안 들어간다). 캡처는 `grim -c`. 사용자의 실제 커서가 움직이므로 한 번에 2~3초 이내로, **버튼·키 이벤트는 절대 보내지 말 것**(위험 구역 5번).
- **다른 항목 위에 겹쳐 놓인 Item의 `HoverHandler`는 켜져 있는 것만으로 그 아래 항목들의 hover를 전부 막는다** (Qt 6.12 실측 2026-10-13, 버리는 설정으로 조건을 하나씩 바꿔 확인: `blocking`이 false여도, 그 Item이 `enabled: false`여도 막는다). 아래 버튼은 `containsMouse`가 안 켜지고(커서 모양만 바뀐다), 클릭하면 Qt가 누르는 순간 hover를 켜는데 leave가 오지 않아 강조와 툴팁이 그대로 남는다. 바 전체를 덮는 상태 뷰(`PowerStrip` 등)의 `HoverHandler`는 반드시 `enabled: <보일 때만>`으로 묶을 것.
- **팝업 스크린샷은 "열기 → sleep → grim → 닫기"를 반드시 한 번의 Bash 호출로 묶을 것.** 권한 프롬프트를 승인하려면 터미널에 포커스해야 하고, 그 순간 팝업이 닫혀 빈 화면이 찍힌다. 명령을 쪼개면 캡처는 반드시 실패한다. 여러 프레임 버스트도 같은 호출 안에서:
  `hyprctl eval 'hl.dispatch(hl.dsp.global("quickshell:control-center"))' >/dev/null; sleep 2; grim -g "600,0 720x420" out.png; hyprctl eval 'hl.dispatch(hl.dsp.global("quickshell:control-center"))' >/dev/null`
- **Qt는 `Behavior`가 소유한 애니메이션에 `finished`를 쏘지 않는다** (실측 2026-08-13: 단독 `NumberAnimation`은 1회 발화, 동일한 것을 `Behavior` 안에 넣으면 5회 실행 모두 0회. 보간 자체는 정상 동작). 따라서 애니메이션 완료를 시그널로 받아 다음 단계를 체이닝할 수 없다 — 1단계를 구동하는 것과 **같은 duration 프로퍼티**에 묶은 `Timer`를 쓰거나, 2단계를 `SequentialAnimation { PauseAnimation; ... }`으로 감쌀 것. (`LockScreen.qml`의 `retractAnim`이 Behavior가 아닌 명시적 애니메이션인 이유가 이것이다.)
- **`PanelWindow.implicitHeight`를 애니메이션되는 값에 바인딩하지 말 것** (실측 2026-08-13). 레이어 서피스가 매 프레임 리사이즈되고, 새 버퍼가 도착하기 전까지 Hyprland가 직전 버퍼를 새 크기로 늘려 그려서 **바 안의 모든 콘텐츠가 애니메이션 내내 세로로 찌그러진다**. 정착 상태는 멀쩡해서 놓치기 쉽다. 서피스는 최대 크기로 한 번만 할당하고 안쪽 Item만 애니메이션할 것 — `mask`/`HyprlandWindow.visibleMask` Region이 포인터 입력과 블러 영역을 좁게 유지해준다 (`shell.qml`의 `PanelWindow { id: center }` 참조).
- 애니메이션 중인 값에 바인딩된 프로퍼티에 **또 `Behavior`를 걸면** 매 프레임 재타겟되어 대략 한 duration만큼 늦게 정착한다. Behavior를 체이닝하는 대신 각각 이징된 소스들의 합으로 만들 것.
- `hyprctl eval`은 반환값을 출력하지 않음(항상 "ok"). 값을 보려면 `error(tostring(...))`로 감싸면 에러 메시지에 실려 나옴.
- `hl.dsp.window.move`는 `{ workspace = N, follow = false, window = "address:0x..." }` 외에 `{ direction = "l|r|u|d", window = ... }`도 지원 (실측 2026-08-12):
  방향 이동은 이웃 타일을 분할하며 재삽입되고 **창의 현재 행/열 쪽을 보존**, 같은 노드 안(형제 방향)으로는 **자리 교환**. 명시적 주소로 백그라운드 워크스페이스의 창도 포커스/워크스페이스 전환 없이 조작 가능.
- `movetoworkspacesilent`(= `window.move({workspace=...})`)는 드롭 지점과 무관하게 대상 워크스페이스의 최근 활성 창 옆에 삽입 (절반 선택은 Hyprland 마우스 휴리스틱). WorkspaceController의 드롭 위치 보정 루프(`runInsertCorrection`)가 이 간극을 메움.

## 위험 구역 — 절대 규칙

1. **세션 잠금을 프로그램적으로 트리거하지 말 것** (`lock-screen` 디스패치 등). 사용자의 실제 세션이 잠긴다. 잠금 라이브 테스트는 항상 사용자 몫.
2. `WlSessionLockSurface.visible`을 읽거나 구독(바인딩/Connections/폴링)하면 **quickshell 자체가 세그폴트** (coredumpctl로 확인됨). `Image.status` 등 다른 프로퍼티 구독은 안전.
3. 잠금 해제는 `finishUnlock()`의 `lockPersistence.lockHeld = false`만 사용(`sessionLock.locked` 바인딩 유지). `.unlock()` 호출은 런타임 "not a function" 에러.
4. `LockScreen.qml`의 루트는 `Scope`이며 `WlSessionLock`의 직계 자식 id는 `WlSessionLockSurface` 내부에서 접근 불가 — 구조를 재편하지 말 것 (파일 상단 주석 참조).
5. **`quickshell:power-launchpad`를 디스패치하지 말 것** (2026-09-01, 실제로 사용자 세션이 잠김). 전원 메뉴(`PowerStrip`)는 열려 있는 동안 상단바 레이어가 키보드를 Exclusive로 쥐고, **숫자 1~5가 항목을 바로 실행한다(1=Lock, 2=Sleep — 둘 다 확인 없음).** 사용자의 무심한 키 한 번이 그대로 잠금/절전으로 간다. 2026-10-13 개편으로 열릴 때 선택이 없고(Enter/Space는 선택이 있을 때만 동작), hover가 선택을 바꾸지 않으며, 확인 화면은 Enter만 받지만 숫자 경로는 그대로다. **파워 메뉴 검증은 코드 리뷰로만.**
6. `shell.qml`의 `LockScreen`은 루트의 첫 번째 객체여야 하고 그 위에 어떤 객체도 선언하지 말 것; `LockScreen.qml` 안에서도 `lockPersistence`와 `sessionLock` 앞에 객체를 추가하지 말 것 (리로드 시 이전 인스턴스를 형제 순번으로 찾는다 — 2026-10-12 실측, `reloadableId`로는 구제되지 않음; 어기면 잠긴 상태에서의 다음 리로드가 잠금 화면을 죽이고 Hyprland의 "lockscreen app died" 화면이 뜬다); 잠겨 있는 동안에는 설정 파일을 저장(리로드)하지 말 것.
7. **`quickshell ipc call lock engage`, `scripts/session-lock.sh <사유>`, `scripts/lid-closed.sh`, `loginctl lock-session`을 실행하지 말 것** (2026-10-13) — 전부 실제로 세션을 잠근다. 읽기 전용인 것은 `quickshell ipc call lock status`와 `session-lock.sh recover`(잠금 의도가 없으면 즉시 종료)뿐이다. **QML을 저장하기 전에 `quickshell ipc call lock status`가 `unlocked`인지 확인할 것** — 로그를 뒤지는 것보다 확실하다. 세션 시작 때 한 번이 아니라 **저장 묶음마다** 다시 확인한다: 작업 도중 사용자가 자리를 비우며 잠근다(2026-10-13, 처음에만 확인했다가 잠긴 채 리로드가 한 번 났다 — 잠금은 유지됐다). 잠겨 있으면 수정을 셸 디렉터리 밖에 모아 두고 풀린 뒤 한 번에 적용할 것.
8. **잠금 요청 뒤 2~3초 안에 쉘이 `secure`를 내지 못하면 브로커가 쉘을 SIGKILL하고 hyprlock을 띄운다.** `engage()` ~ `secure` 경로에 메인 스레드를 막는 일을 넣지 말 것. `$XDG_RUNTIME_DIR/quickshell-lock/`의 파일은 **지우지 말고 비울 것**(아래 "잠금 경로" 참조).

## 확립된 컨벤션

### UI 문자열 언어
- 라벨, 툴팁, `Accessible.name`, `notify-send` 문구 등 사용자에게 보이는 문자열은 모두 영어로 쓴다.
- 한국어는 기기 이름, 알림 본문, 가사처럼 사용자/외부 데이터에만 나타날 수 있다.

### 팝업 퇴장 = 컴포지터 주도 (2026-08-12 확정)
- 팝업은 닫힐 때 즉시 unmap (`visible: open`). 페이드아웃은 Hyprland가 블러와 함께 처리:
  xdg 팝업(PopupWindow)은 `fadePopupsOut`(180ms, almostLinear, In은 의도적으로 비활성 — QML 입장 페이드와 중복 방지), 레이어 서피스(PanelWindow)는 기존 `layersOut`(150ms).
- **QML 퇴장 페이드(`closing` 플래그 + closeTimer로 서피스 유지) 패턴을 재도입하지 말 것.** 블러가 이진 알파 마스크(ignore_alpha)라 페이드 끝에 뿅 사라지는 문제 때문에 제거했다.
- ~~예외: `SidePanel.qml`은 슬라이드 퇴장~~ (2026-09-09 폐기) — 사이드패널도 이제 `visible: open`으로 다른 팝업과 동일하게 동작한다. 슬라이드가 없어졌으므로 창을 패널 폭보다 400px 넓게 잡던 것도 제거했다(그 투명 영역이 포커스 그랩으로 닫히지 않고 클릭을 먹고 있었다). `visibleMask`/`blurRegion`은 이제 고정 지오메트리.
- **예외: `WorkspaceCamera.qml`은 착지/닫기 줌인 애니메이션을 허용한다** (2026-10-07). 카메라는 불투명하고 100%에서 실제 화면과 정확히 겹친 뒤 unmap되므로 반투명 페이드의 블러 팝이 생기지 않는다. 서피스 크기는 고정하고 명시적 애니메이션 완료 시 unmap한다.

### 팝업 등장 = 단일 패턴 (2026-09-09 확정)
- 모든 팝업은 **fade + `scale: Tokens.scaleModalEnter`(0.96) → 1**, `Tokens.durModalEnter`, `Tokens.easeEmphasis` + `easing.overshoot: Tokens.overshootModal`. 상단바 컨트롤 센터 본문과 같은 성격이다.
- **오버슈트 값은 `overshootBar`와 같이 쓸 수 없다.** OutBack의 오버슈트는 *이동량의 비율*이라, 바의 272px 성장에서 0.75는 5.5px지만 scale 0.04 변화에서는 0.0008px로 안 보인다. 그래서 팝업은 별도로 `overshootModal = 3.0`(이동량의 25%, 즉 scale ~1.010)을 쓴다.
- **scale이 1을 넘으므로 패널이 자기 Wayland 서피스 밖으로 나간다.** 서피스 밖은 잘려서 그 프레임 동안 둥근 모서리가 각지게 된다. 대응은 두 가지고, 팝업 구조에 따라 갈린다:
  - 패널이 창을 꽉 채우는 팝업(Settings)은 `anchors.margins: overshootRoom`으로 패널을 안쪽으로 밀어 여유를 만든다.
  - `visibleMask`/`blurRegion`을 패널 지오메트리로 만드는 팝업(SidePanel이 유일)은 **그 Region들도 `overshootRoom`만큼 부풀려야 한다.** `scale`은 `panel.width/height`를 바꾸지 않으므로 마스크는 자동으로 따라오지 않고, 보더가 마스크 경계에서 잘린다.
  - 두 경우 모두 여유 크기는 `Tokens.modalOvershootRoom`에서 계산한다(`overshootModalPeak * (1 - scaleModalEnter)`).
- **`PopupWindow`(xdg 팝업)에서는 `OpacityAnimator`/`ScaleAnimator`가 보간하지 않고 스냅한다** (실측 2026-09-01, 서피스 map 시점에 렌더 스레드 노드가 준비되지 않음). 등장 애니메이션은 `NumberAnimation`을 쓸 것. `PanelWindow`(레이어 서피스)에서는 Animator가 정상 동작한다(예전 `PowerLaunchpad`가 유일한 사용처였고 현재는 없다).

### 다크/딤/라이트 모드 (2026-10-14)
- Settings → Appearance → **Theme → Mode: Dark / Dim / Light / Auto**. Dim = 중간 회색 유리(샘플 surface OKLCH L 0.40, 패널 알파 0.82) + 밝은 글자, Light = 연회색 유리(L 0.80, 알파 0.78 — 흰색 아님, 사용자가 L 0.95는 너무 하얗다고 함) + 어두운 글자. Dim의 L·알파는 실측으로 정했다: L 0.46/알파 0.66에서는 밝은 벽지 위 대비 통과가 42장 중 29장(흰 글자도 같이 흐려진다는 뜻), L 0.40/0.82에서 41장(최저 4.21:1). 샘플러는 Light에서는 어둡게만, Dim에서는 밝게만 대비를 맞춘다. `shell.qml`의 `colorScheme`(저장됨) → `effectiveColorScheme`(Auto는 샘플러의 `dynamicAccentWallpaperTone`을 따름) → `AppTheme.colorScheme`(다이내믹 액센트가 켜져 있으면 `themeColorScheme` 경유). Palette(Initial/Current) 선택은 2026-10-20에 없앴다 — Current로 고정.
- 샘플러 `--scheme dark|dim|light`. 출력 `scheme` 줄이 `dynamicAccentScheme`(저장됨)이 되고, **AppTheme은 `dynamicAccentScheme === colorScheme`일 때만 샘플 팔레트를 쓴다**(`useDynamic`). 모드 전환 직후 재샘플이 끝나기 전엔 반대 모드의 surface가 남아 있으므로 그동안은 해당 모드의 정적 팔레트로 그린다.
- 샘플링 중 들어온 요청은 버리지 않고 `dynamicAccentResamplePending`으로 한 번 더 돈다 — Auto에서는 새 벽지 샘플이 끝나며 모드가 바뀌고, 그 모드의 팔레트를 다시 뽑아야 한다.
- **잠금 화면은 항상 다크**: `LockScreen` 블록은 별도 `AppTheme { id: lockTheme }`(colorScheme "dark", 다크 샘플일 때만 다이내믹)을 바인딩한다. `lockTheme`은 `theme` 바로 뒤에 선언돼 있다(위험 구역 6번 — LockScreen 위에 두지 말 것).
- **패널 위 반투명 선·트랙·호버는 흰색 리터럴이 아니라 `textColor`에 알파**(다크/딤에선 사실상 흰색, 라이트에선 어두운 선). 채움 위 글자/아이콘은 `Qt.darker(fill)`가 아니라 채움 휘도로 고른다(`readableOn()` — ControlCenter 슬라이더, CircularGauge). 오류 텍스트는 `warningColor`. 새 색은 반드시 테마 프로퍼티에서 받을 것. 그대로 둔 것: LP/슬리브 광택·그림자, 앨범 아트 하이라이트, 마스크용 `white`.

### 블러
- 레이어룰 `blur-quickshell` (`window-rules.lua`): namespace `^quickshell$`, `blur_popups = true`, `ignore_alpha = 0.01`.
- Hyprland 블러는 픽셀 단위 **이진** 마스크 — 강도를 서서히 줄이는 API 없음. 클라이언트 측 페이드 중에는 블러가 풀 강도 유지됨을 전제로 안무를 설계할 것.
- **블러 강도 슬라이더는 `size`와 `passes`를 함께 정한다** (2026-10-14, `Settings.blurGeometry()`). 듀얼 kawase의 도달 거리는 대략 `size × 2^passes`라서, 예전처럼 passes 2 고정에 size만 키우면(최대 14) 계단·블록 아티팩트가 생긴다. 반경 `8 + 강도/2`를 유지하면서 size ≤ 7이 되는 최소 passes(1–4)를 고른다.
- **brightness/contrast/vibrancy/noise는 벽지를 따른다.** 샘플러가 `blur*` 키로 내보내고 `shell.qml`의 `applyDynamicBlur()`가 `CompositorConfig.apply`로 넣는다(설정에 `dynamicAccentBlurParams`로 저장, 부팅 시 재적용). 밝은 패널 배경일수록 brightness·contrast를 낮춰 반투명 패널이 뿌옇게 뜨지 않게 한다. Dynamic Accent를 끄면 `hyprctl reload`로 `look-and-feel.lua` 값으로 돌아가고, 그 reload가 size/passes도 되돌리므로 `windowBorderProcess.onExited`가 블러 강도를 다시 적용한다.

### 컨트롤 센터 본문 (2026-09-09)
- 3열 구조이고 폭은 고정 px가 아니라 `leftColumnFraction`/`rightColumnFraction` 비율이다. 세로는 **가장 긴 중앙 컬럼**(SYSTEM 라벨 + 게이지 2개 + DISK/NET 그래프 2줄 + 미디어 패널)에 맞춰 `Tokens.controlCenterHeight`를 정한다.
- **세 컬럼 모두 `Column`이 아니라 `Item` + (상단 `Column` / 하단 앵커 요소)** 구조다 — 위에서만 쌓으면 남는 높이가 바닥에 큰 구멍으로 몰린다. 좌측은 날씨+세션+퀵액션 그룹, 중앙은 미디어 패널, 우측은 슬라이더 카드를 `anchors.bottom`으로 고정해 세 컬럼이 같은 밑변을 공유한다. 하드 스택은 좌측뿐이고, 중앙·우측은 각자 마지막 카드가 늘어나며 남는 높이를 흡수한다.
- **날씨 카드는 캘린더 아래가 아니라 하단 그룹에 있다.** 캘린더는 달에 따라 5주/6주로 바뀌어서, 그 아래 놓인 것은 무엇이든 달이 넘어갈 때마다 `calendarRowHeight`만큼 위아래로 움직인다.
- **미디어 패널(`MediaLpPanel`)은 남는 높이를 받아도 안전하다** — 내부가 위에서부터 쌓이는 구조가 아니라 뷰포트 상/하단에 각각 앵커돼 있어서, 높이가 늘면 가운데 LP 밴드가 덜 잘릴 뿐이다. `viewportHeight: 128`은 하한값.
- `SystemMetrics.active`는 컨트롤 센터가 열려 있을 때만 true다. **그래프용 히스토리(`diskHistory`/`netHistory`)만은 예외로 항상 수집한다** — 열 때마다 빈 축에서 48초를 기다리게 할 수는 없다. 순간값 readout을 추가할 때는 `active` 게이트를 따르고, 히스토리성 데이터만 상시 타이머에 얹을 것.
- 텍스트 위계는 **3단**이다: `textColor`(값) > `mutedTextColor`(라벨·상태) > `faintTextColor`(맥락 — uptime, 데스크톱 이름, 지역명, 그래프의 보조 수치, 배터리 잔여시간). 2단만 쓰면 값과 그 값을 수식하는 정보가 같은 무게로 읽혀 모든 카드가 동등하게 중요해 보인다.
- **바깥 클릭 닫기 = `outsideClickShield`** (2026-10-21, `shell.qml`의 `PrivacyCovers` 바로 뒤·`center` 앞): 컨트롤 센터·Settings가 열려 있을 때 전체 화면으로 펴지는 투명 Top 레이어. 컨트롤 센터에 `HyprlandFocusGrab`을 쓰지 않는 이유: 바 레이어의 키보드 모드가 바뀔 때마다(Launch 탭 전환) Hyprland가 그랩을 해제했고(실측, 50ms 지연 재무장으로도 간헐 해제), 빈 바탕화면 클릭은 awww 서피스가 입력을 받지 않아 어떤 그랩도 해제하지 못한다. PrivacyCovers처럼 절대 unmap하지 않고 평소엔 1×1 + 빈 마스크다 — 구조를 바꾸는 리로드 뒤엔 `hyprctl layers`에서 바(`quickshell`)보다 아래인지 확인할 것.
- 오버레이 상호배제는 `shell.qml`의 `closeOverlaysExcept(keep)` 하나로 처리한다. GlobalShortcut과 컨트롤 센터 퀵 액션이 같은 함수를 쓴다 — 복사본을 두면 오버레이가 추가될 때 갈라진다. **`keep === "power"`는 컨트롤 센터도 닫지 않는다** — 전원 메뉴와 컨트롤 센터는 같은 바의 두 상태라 `CenterBar.setPowerMenuOpen()`이 한 번의 리사이즈로 직접 넘겨받는다.
- 퀵 액션에 Wi-Fi/Bluetooth를 넣지 말 것 — 우측 컬럼에 이미 토글 행이 있고, 같은 상태에 컨트롤이 둘이면 패널이 자기모순을 일으킨다. 현재 4칸은 **DND / 야간 조명 / 프라이버시 모드 / 폰 화면(scrcpy)**이고 전부 모드다 (2026-10-13). Clipboard 타일은 사용자 요청으로 뺐다 — 한 행에 4개만 둔다. 전원 프로필(성능 모드) 선택기는 퀵 액션에서 빠져 Settings → System → Power의 "Performance Mode" 카드로 옮겼다(사용자 요청). 폰 타일은 `PhoneMirrorService` → `scripts/phone-mirror.sh`를 부르고, 컨트롤 센터가 열려 있거나 미러링 중일 때 상태를 폴링한다(`watching`은 `Binding`으로 묶음). scrcpy가 시작 크기 360x780을 요청하고 Hyprland는 창 크기를 고정하지 않는다. **회전 시 scrcpy 자신의 리사이즈 요청은 Hyprland가 무시한다**(실측 2026-10-14: 프레임은 2340x1080으로 바뀌는데 창은 360x780 그대로라 가로 화면이 가는 띠로 레터박스됨). 그래서 `start`가 `phone-mirror follow-window <pid> <로그 줄>`을 분리 실행해 로그의 `Texture …: WxH` 줄을 따라 `hl.dsp.window.resize`로 긴 변 780px에 맞추고, `PhoneMirrorService`가 크기 변경을 감지해 하단 오른쪽에 다시 배치한다. scrcpy의 stdout은 파일로 갈 때 종료 시에만 플러시되므로 `stdbuf -oL`로 띄운다(빼면 watcher가 아무것도 못 읽는다). 기본은 오디오 전달을 켜고 (`--no-audio`로 끌 수 있음), 미러링 중 `--turn-screen-off`로 실제 폰 화면을 끄며 scrcpy가 종료될 때 복구한다; `phone-mirror config screen-off off`로 화면 끄기를 끌 수 있다. 무선 디버깅 포트는 켤 때마다 바뀌고 mDNS가 없어 `adb connect`에 새 포트가 필요하다. `Process.exec([...])`는 명령 전체를 교체하므로 첫 원소는 반드시 실행 파일 경로다(스크립트 stub 테스트로는 이 실수가 안 잡힌다).
- **모드 타일은 각자 `activeColor`를 갖는다** (ToggleRow처럼 `stateColor` 공유가 아님). 라벨 없는 타일 둘이 같은 색으로 켜지면 "모드 하나가 켜졌다"는 알겠는데 어느 쪽인지는 모른다. DND는 `warningColor`, 야간 조명은 셰이더의 곱셈값(`NightLightService.tint()`)을 텍스트 색에 적용한 것 — 화면이 어떻게 변할지를 타일이 미리 보여준다.
- `Tokens.controlCenterHeight`는 **content + 28**이다 (`padPanel` 2×14). **`barHeight`를 빼지 말 것** — 본문은 y 0에 놓이고 헤더 행은 열릴 때 페이드아웃하며 자기 44px를 넘겨준다. 한 번 더 빼면 그만큼이 *바닥*에 아무것도 그리지 않는 구멍으로 남는다(실측: 뷰포트 466 / 본문 422 / 구멍 44).
- 컬럼 실측(2026-09-09): 중앙 371(미디어 패널 하한 기준), **좌측은 6주짜리 달에서 380 / 5주짜리에서 362**. 즉 구속 조건은 5·8월형 달의 좌측 컬럼이고 **408 미만이면 거기서 하단 그룹이 잘리는데 Tokens.qml에서는 안 보인다** — 줄이기 전에 반드시 컬럼 높이를 로그로 실측할 것.
- 본문 여백은 **네 면 모두 `padPanel`**이다. 좌측만 `space5`(24)였던 시절이 있는데 코드 어디에도 이유가 없었고, 좌우가 24/14로 어긋나 보였다.
- **우측 컬럼의 슬라이더 카드는 콘텐츠 크기가 아니라 `anchors.top`(토글 하단) + `anchors.bottom`으로 늘린다.** 좌측 5개 / 중앙 4개 / 우측 3개라 남는 높이가 항상 여기로 몰리고, 그 양은 패널 높이뿐 아니라 **UPower가 잔여시간 추정을 내놓느냐에 따라서도** 움직인다. 고정 트랙 높이로 쫓아가면 레이아웃 바꿀 때마다 재조정해야 한다. `Tokens.sliderTrackHeight`는 이제 하한값이다.
- **`SvgIcon`은 자기 부모의 `verticalCenter`에 스스로 앵커한다.** `anchors.bottom`/`top`을 걸 때는 `anchors.verticalCenter: undefined`로 먼저 풀어야 한다 — 안 그러면 Qt가 "cannot specify both"로 경고하고 앵커 하나를 버린다.
- 슬라이더(볼륨/밝기)는 **아이콘이 트랙 안쪽 하단에** 있고 수치는 트랙 위에 있다. 아이콘 색은 채움이 글리프 중심선을 지나면 `Qt.darker(fillColor, 4)`로 뒤집힌다 — 액센트 채움 위에서 밝은 텍스트 색은 대비가 거의 없다. 트랙은 `clip: true`여야 한다(채움의 둥근 윗변이 트랙의 둥근 아랫변 밖으로 삐져나온다).
- 미디어 트랜스포트는 **폰트 글리프가 아니라 원형 버튼 + Lucide 아이콘**이다. 글리프는 크기·굵기·세로정렬이 폰트 패밀리에 좌우되고, 히트 영역이 글리프의 잉크 넓이(일시정지 막대 몇 px)에 불과했다. 재생/일시정지만 `primary`로 반전(textColor 채움 + `discColor` 글리프)한다.
- **어느 MPRIS 클라이언트를 따를지는 `PlayerTargetService`가 단독으로 정한다.** 접힌 바(`MediaVinyl`)와 컨트롤 센터 플레이어가 반드시 같은 플레이어를 잡아야 한다 — 선택 칩은 후자에, 디스크는 전자에 있어서 둘이 어긋나면 패널이 자기모순을 일으킨다. 예전에는 `MediaVinyl` 안에 "spotify 우선"이 하드코딩되어 있었고 칩은 아무것도 안 했다.
- 타깃은 `targets` 배열(라벨 + 소문자 부분문자열 토큰)로 정의하고 칩 클릭이 순환시킨다. 토큰은 `identity + desktopEntry + dbusName`을 소문자로 이어붙인 문자열에 매칭한다 — SoundCloud 데스크톱 앱은 `'soundcloud desktop  org.mpris.mediaplayer2.soundcloud_desktop'`으로 잡힌다(`desktopEntry`가 비어서 공백이 둘). **`All`은 빈 토큰**이라 별도 분기가 아니다.
- 타깃 앱이 안 떠 있으면 재생 중인 것 → 아무거나 순으로 **폴백한다.** Spotify가 닫혔다고 패널이 비는 것보다 낫고, 칩은 어차피 "무엇을 따르려 하는지"를 계속 말한다.
- 인라인 `component`에서 **바깥 스코프의 id 참조는 동작한다**(실측: `quickActions.tileSize` → 40). Qt6 qmllint가 "Unqualified access"로 경고하지만 정상 패턴이다.
- 네트워크 처리량은 **기본 경로 인터페이스 하나만** 읽는다(`/proc/net/route`의 destination 00000000, metric 최소). 비루프백 인터페이스를 합산하면 VPN 터널 바이트가 그 아래 물리 링크에서 한 번 더 세어지고 docker 브리지/veth까지 얹힌다.

### 컨트롤 센터 탭 통합 (2026-09-17) — 사이드패널 폐지
- **`SidePanel.qml`과 `components/sidepanel/`는 삭제되었다.** 알림·Wi-Fi·블루투스·볼륨은 이제 사이드패널이 아니라 상단 `ControlCenter`의 **탭**이다: Overview(기존 3열 대시보드) / Notifications / Wi-Fi / Bluetooth / Volume, `CenterBar.qml`의 `activeTab`(+ `connectivityMode`)이 소스오브트루스다. 탭 콘텐츠는 `components/controlcenter/ControlCenter*.qml`로 이식되었다(뒤로가기 버튼 제거 — 탭 내비게이션 자체가 유일한 이동 수단).
- **탭 내비게이션은 패널 왼쪽 가장자리의 세로 아이콘 레일이다** (`ControlCenter.qml`의 `contentRow` → `tabRail` Column), 가로 탭 바가 아니다. 처음엔 가로 바로 만들었다가 되돌렸다 — 가로 바는 높이를 잡아먹어서 `Tokens.controlCenterHeight`를 키우거나(패널이 탭 전환마다 커지는 게 사용자 요구사항 위반) `bodyRow`의 딱 맞게 튜닝된 세로 여백을 깎아야 했는데(6월형 달에서 11px 부족, 실측함), 세로 레일은 **폭**을 쓰므로 둘 다 필요 없다 — `leftColumnFraction` 등이 이미 `bodyRow.width`의 비율이라 레일 폭만큼 좁아진 너비에 알아서 재배치된다.
- **패널 높이는 탭 기능을 넣기 전과 완전히 동일한 `Tokens.controlCenterHeight = 422`다.** `bodyRow`의 컬럼 높이 수치(371/380/362 등, 위 Tokens.qml 주석)는 전혀 건드리지 않았다 — 세로 레일 방식이라 애초에 손댈 필요가 없었다.
- **탭 페이지의 제목·캡션 행은 첫 글자만 대문자(Sentence case)다** (2026-10-21, 사용자 요청). 전부 대문자는 Overview 탭에만 남는다. `ControlCenterSectionLabel`은 더 이상 `toUpperCase()`/자간을 걸지 않으므로 넘기는 문자열이 그대로 보인다. `TimerService.phaseName()`도 Sentence case이고, Overview는 `TimerService.label.toUpperCase()`로 따로 대문자화한다.
- **탭 페이지 개편 (2026-10-21, 사용자가 준 탭별 디자인 비평 반영):** 스크롤 목록의 가장자리 페이드는 패널색 그라디언트를 덧칠하지 않고 `layer.enabled` + `OpacityMask`(숨긴 그라디언트 Rectangle, 위/아래는 넘친 내용이 있을 때만)로 한다 — 반투명 카드 위에 덧칠하면 띠가 보인다. **이미 로드된 파일에 인라인 `component`를 새로 추가하면 라이브 리로드가 "X is not a type"으로 실패한다** (Quickshell 0.3.2, 2026-10-21 버리는 `quickshell -p` 설정으로 재현: 기존 component는 되고 새로 더한 것만 실패, 같은 파일로 새로 시작하면 정상). 선언 위치·이름·내용과 무관하다 — 새 인라인 component를 넣었으면 `systemctl --user restart quickshell`(잠금 상태가 unlocked인지 먼저 확인)로 적용할 것. 이 때문에 알림 탭의 페이드 마스크는 component 없이 목록마다 인라인으로 쓰여 있다. `ControlCenterSmallButton`에 `ghost`(반투명 기본 채움)·`danger`(경고색, 연결 해제 등), `ControlCenterPageHeader`에 `countAccent`가 있다. 알림 도착 시각은 `NotificationService.arrivals`/`arrivalTime()`/`formatAge()` — Quickshell 알림에는 시각이 없어서 셸이 기록하며, 재시작 때 되살아난 알림은 그 시점으로 찍힌다. Wi-Fi 목록은 `parseWifiNetworks()`에서 연결된 것을 맨 앞에 둔다. 볼륨 탭 레벨 미터는 `PwNodePeakMonitor.peaks`(채널별, dB = 60·log10)를 50ms로 읽는다.
- 이식된 페이지들은 `panel`이 아니라 **`host`** 프로퍼티로 색상/함수를 받는다(예전 사이드패널 PopupWindow 대신 `ControlCenter` Item이 온다는 뜻). `ControlCenter.qml`이 `panelCardColor` 등 예전 이름 그대로의 별칭 프로퍼티와 `clamp01`/`nodeTitle`/`setNodeVolume`/`toggleNodeMute`/`closeLaunchPage`/`closeConnectivityManager`를 제공해서 이식된 파일들은 거의 손대지 않았다.
- **`activeTab`/`connectivityMode`는 `CenterBar`가 소유하고, `ControlCenter`는 읽기 + `tabRequested(tab, mode)` 시그널로 변경을 요청만 한다.** `ControlCenter.qml` 안에서 `controlCenter.activeTab = ...`처럼 직접 대입하면 `CenterBar`가 걸어둔 바인딩이 끊긴다 — 반드시 시그널을 emit할 것.
- Wi-Fi/Bluetooth는 여전히 같은 "connectivity" 탭의 두 모드이고, 탭 바에는 별도 아이콘 두 개로 노출된다. 선택 표시는 `activeTab === "connectivity" && connectivityMode === "wifi"/"bluetooth"`를 **둘 다** 비교해야 한다(하나만 보면 두 탭이 같이 켜진다).
- 두 스캔 폴(`ConnectivityService.scanning`, `BluetoothService.scanning`)은 `Binding`으로 `controlCenter.active && activeTab === "connectivity"` + 모드에 묶는다 — 블루투스 쪽은 3초마다 busctl tree + 디바이스당 프로퍼티 4개다.
- **컨트롤 센터를 닫으면 `activeTab`이 무조건 "overview"로 리셋된다** (`CenterBar.setControlCenterOpen(false)`에서). 마지막으로 보던 탭을 복원하지 않는다 — "한눈에 보기"가 목적인 패널이라 매번 대시보드로 여는 게 낫다는 판단. 탭 선택은 더 이상 `settings.json`에 저장되지 않는다(`sidePanelSelectedLaunchPage`/`sidePanelConnectivityMode` 제거됨. `sidePanelWallpaperDir`/`sidePanelWallpaperViewMode`는 이름만 같을 뿐 Settings 벽지 탭 소유라 그대로 남아있다).
- 알림 벨(collapsed 헤더)과 `SUPER+A`(`quickshell:notifications` 디스패치, 예전 `quickshell:side-panel`)는 둘 다 `centerBar.openControlCenterTab("notifications", "")`로 수렴한다 — 이미 다른 탭으로 열려 있으면 닫았다 여는 대신 탭만 전환한다.

### Launch 탭 모드 / 클립보드 (2026-10-08)
- **클립보드 히스토리는 별도 팝업이 아니라 Launch 탭의 세 번째 모드다** (Apps / Files / Clipboard). `ClipboardHistory.qml`은 삭제되었다. `SUPER+V`(`quickshell:clipboard-history`)는 `("launch", "clipboard")`로 수렴한다 (Overview의 Clipboard 퀵 액션은 2026-10-13에 제거).
- **`launchMode`도 `connectivityMode`와 같은 소유 규칙이다**: `CenterBar`가 소유하고 `ControlCenterLaunchPage`는 `host.launchMode`를 읽기만 하며 `host.tabRequested("launch", mode)`로 변경을 요청한다. 빈 mode는 `launcherDefaultTab`(Apps/Files)으로 해석된다.
- 토글 판정은 "클립보드냐 아니냐"만 본다 — `SUPER+O`는 Apps/Files에서 닫고 Clipboard에서는 Apps로 전환, `SUPER+V`는 그 반대.
- **`ListView`의 `model`과 `delegate`를 모드에 따라 같이 바꾸면 순서가 보장되지 않는다.** 전환 순간 클립보드 델리게이트가 앱 객체를 받는다(실측: `Unable to assign [undefined]` 경고 24줄). 델리게이트는 `modelData`의 필드를 직접 바인딩하지 말고 강제 변환한 자체 프로퍼티(`isImage`/`previewText`/`metaText`)를 거칠 것.
- 클립보드 내용은 신뢰할 수 없는 입력이다 — 표시하는 `Text`는 전부 `textFormat: Text.PlainText`.
- 상단바 레이어의 키보드 포커스는 `focusable`이 아니라 `WlrLayershell.keyboardFocus` 3단(None / OnDemand / **Launch 탭과 전원 메뉴만 Exclusive**)이다. OnDemand는 클릭·호버 때만 키보드를 넘겨서, 단축키로 연 탭은 키를 못 받는다. 실제 포커스 확인은 `Window.active`로 — `activeFocus`는 포커스가 없어도 true다.

### 전원 메뉴 = 바 변형 (2026-10-13)
- **`PowerLaunchpad.qml` / `PowerConfirmation.qml`은 삭제되었다.** 전원 메뉴는 `CenterBar`가 372×84 스트립으로 변형되는 상태(`powerMenuOpen`)이고 내용은 `PowerStrip.qml`이다. 다섯 동작은 60px 정사각 타일이다(inset = gap = 12, 반경은 바 반경 − inset으로 동심; 76px → 68px는 사용자가 차례로 과하다고 봤다, 2026-10-13). 확인(Logout/Reboot/Shutdown)도 같은 스트립 안에서 뷰만 바뀐다. 글로벌 이름 `power-launchpad`와 `shell.qml`의 `togglePowerLaunchpad()`는 Hyprland 바인드 때문에 이름을 그대로 뒀다.
- 크기 우선순위는 **지문 프롬프트 > polkit 프롬프트 > 전원 메뉴 > 컨트롤 센터 > 접힌 바**다. 지문 요청이 오면 메뉴를 닫고(`closeForFingerprintRequest`), 메뉴가 열려 있는 동안 프롬프트는 `blocked`다.
- **`powerMenuEntering`은 `expanding`과 같은 이유로 `powerMenuOpen`보다 먼저 대입한다** (Behavior는 시작 시점에 duration을 읽는다). 컨트롤 센터에서 넘어올 때는 `powerMenuOpen`을 먼저 켠 뒤 컨트롤 센터를 닫아야 폭/높이가 접힌 크기를 거치지 않는다.
- 스트립이 키보드를 Exclusive로 쥐므로 바깥 클릭으로 닫히게 `center` 창 안에 `HyprlandFocusGrab`이 있다. 루트가 아니라 `center` 안에 둔 것은 위험 구역 6번(루트 형제 순번) 때문이다.
- **이미 매핑된 레이어에서 `keyboardFocus`를 Exclusive로 바꾸는 것과 같은 턴에 `HyprlandFocusGrab`을 켜면 Hyprland가 그랩을 즉시 해제한다** (실측 2026-10-13, 버리는 설정으로 측정: 동시 활성화 → 3ms 뒤 `cleared`, 1ms만 늦춰도 유지). `onCleared`가 메뉴를 닫으므로 증상은 "단축키를 눌러도 반응 없음"이다. 그래서 그랩은 `powerMenuOpen`이 아니라 `powerGrabArmed`에 묶여 있고, 이 값은 `centerBar.Window.active`가 참이 된 뒤 50ms 타이머가 켠다. 열 때 매핑되는 창(Settings 등)은 해당 없음.
- **타일 넓어짐 (2026-10-13):** hover되거나 키보드로 선택된 타일은 60 → 120px로 넓어지며 아이콘 옆에 이름이 나오고, 스트립 폭도 타일당 60px 늘어난다(372 / 432 / 492). 확인 화면은 456px다(넓어진 타일 하나 분 432 + `confirmExtraWidth` 24, 2026-10-14 사용자 요청): 좌우 여백이 타일의 12px가 아니라 `confirmInset`(24px)이고, 늘린 만큼 스트립이 넓어져 문구 영역(215px)은 그대로다. 그래서 넓어진 타일 ↔ 확인 전환에서 바가 24px 움직인다. 타일은 `reveal`(0..1) 하나로 폭·아이콘 위치·이름 투명도를 몰고, 바는 자기 `Behavior on width`로 `stripWidth` 목표값을 따라간다 — **두 애니메이션의 duration/easing이 같아야**(`durBarCollapse`/`easeStandard`) 타일 줄과 바가 프레임마다 맞는다. 그래서 `expandedExtra`(넓어진 px)는 바인딩이 아니라 `syncExpansion()`이 대입하고, 그 직전에 `resizeRequested()`를 보내 `CenterBar`가 `expanding = false`로 내리게 한다(열릴 때 쓴 overshoot 곡선을 물려받지 않도록). `expandedExtra`를 바인딩으로 바꾸거나 타일 쪽 곡선만 바꾸지 말 것. `hoveredIndex`는 타일에 들어갈 때만 대입되고 루트 `HoverHandler`가 "포인터가 바를 떠남"일 때만 지운다 — 타일 사이 틈에서 지우면 바가 줄면서 다른 타일이 포인터 밑으로 밀려와 진동한다. hover는 여전히 `selectedIndex`를 건드리지 않는다.
- **세션 종료 아웃트로 (2026-10-14):** Logout/Reboot/Shutdown은 `PowerStrip`이 직접 실행하지 않고 `sessionEndRequested(label, command)` → `CenterBar.powerSessionEndRequested` → `shell.qml`의 `sessionOutro.begin()`으로 넘긴다. `components/SessionOutro.qml`이 로그인 스플래시와 같은 화면(`SplashCover`)을 데스크톱 위에 페이드인(360ms)시키고, 시작 3초 뒤(`coverDuration`, 사용자 지정) 명령을 실행한다. **명령은 애니메이션 완료가 아니라 벽시계 `Timer`가 실행한다** — 화면이 안 그려져도 종료는 된다. 명령이 0이 아닌 코드로 끝나거나(inhibitor 등) 15초가 지나도 세션이 살아 있으면 덮개를 걷는다. 레이어 네임스페이스는 스플래시와 같은 `quickshell-splash`(`no_anim` 룰 공유)이고 키보드는 잡지 않는다. `SessionOutro`는 루트의 **맨 끝**에 선언돼 있다(위험 구역 6번). 확인: `quickshell ipc call outro preview` — 아무것도 실행하지 않고 덮개만 약 4초 보여 준다(안전).
- 안전 규칙(되돌리지 말 것): 열릴 때 `selectedIndex = -1`, hover는 시각 강조만, 확인 화면은 Enter만 실행(Space·숫자는 삼킨다). 숫자 1~5 즉시 실행은 의도된 빠른 경로다.

### polkit 인증 프롬프트 = 바 변형 (2026-10-13)
- **이 쉘이 세션의 polkit 에이전트다** (`PolkitService.qml`의 `PolkitAgent`, D-Bus 경로 `/org/quickshell/PolkitAgent`). 다른 에이전트(polkit-kde-agent 등)를 자동 시작에 넣으면 등록이 충돌한다. UI는 `PolkitPrompt.qml`이고 `CenterBar.authOpen` 상태에서 바가 420px 프롬프트로 변형된다.
- `authOpen`은 호출자가 여는 것이 아니라 `CenterBar.syncAuthOpen()`이 `PolkitService.active`를 따라 정한다. 전원 메뉴·컨트롤 센터는 넘겨받고, 이미 떠 있는 지문 프롬프트는 끝날 때까지 기다리며, `authOpen`인 동안 지문 프롬프트는 `blocked`다(리더 자체는 동작한다). `authEntering`은 `powerMenuEntering`과 같은 이유로 `authOpen`보다 먼저 대입한다.
- 프롬프트가 뜨면 레이어가 키보드를 Exclusive로 쥔다. 바깥 클릭으로 닫히지 않고(포커스 그랩 없음) Esc·X·요청 측 취소로만 닫힌다. Settings·오버뷰는 자기 포커스 그랩이 키보드를 쥐고 있어서 `shell.qml`이 `authOpen`에서 닫는다.
- **비밀번호 검증은 PAM `polkit-1`(= `system-auth`)이고 `pam_faillock`이 같이 센다.** 틀린 시도 3번이면 잠금 화면·sudo까지 10분 잠긴다. 그래서 빈 입력은 제출하지 않고, **검증할 때 틀린 비밀번호를 넣어 보지 말 것.** 실패 뒤 재질문은 Quickshell이 세션을 다시 열어 주는 것이다(`AuthFlow.failed`).
- 검증 수단: `quickshell:polkit-prompt-demo` 글로벌(가짜 요청, polkit·PAM을 건드리지 않음, `fail` 입력만 거부) — 키보드가 Exclusive라 다른 팝업처럼 ~1.5초만. 실제 경로는 `timeout 1.4 pkcheck --action-id org.freedesktop.policykit.exec --process $$ -u`(권한 확인만 하고 아무것도 루트로 실행하지 않는다, 타임아웃이 요청을 취소한다).
- 이 계정은 `wheel`이 아니라서 polkit 기본 규칙(`unix-group:wheel`)에 해당자가 없고, 프롬프트는 **root의 비밀번호**를 묻는다(실측). 본인 비밀번호로 바꾸려면 `/etc/polkit-1/rules.d/`에 관리자 규칙이 필요하다(root 작업).

### 캡처 표시 (2026-10-13)
- 접힌 바의 마이크/카메라/화면 공유 아이콘은 `PrivacyService.qml`이 PipeWire 그래프에서 읽는다. 기준은 "장치(또는 포털의 화면 스트림) → 프로그램 입력 스트림" 링크다. 싱크 모니터를 녹음하는 것은 소스가 싱크라서 마이크로 치지 않는다(실측).
- **PipeWire를 거치지 않는 것은 보이지 않는다**: V4L2로 직접 연 카메라, 포털 없이 wlr-screencopy로 찍는 녹화기(wf-recorder, grim). Hyprland의 `screencast` 이벤트는 이 쉘 자신의 `ScreencopyView`(오버뷰 미리보기)에도 반응하고 누가 찍는지 알려 주지 않아서 쓰지 않았다.
- 화면 공유 노드는 xdg-desktop-portal-hyprland가 만드는 `Video/Source` 스트림이고(소스 확인), 카메라와는 노드 이름(`v4l2_input.*` / `libcamera_input.*`)으로 구분한다. **카메라·화면 공유 쪽은 실제 캡처로 검증하지 못했다** — 마이크만 `pw-record`로 확인했다.
- 프로그램 이름은 바인드된 노드의 `properties`에만 있어서 입력 스트림 전체를 `PwObjectTracker`에 넣는다. 이름 목록은 배열이 아니라 문자열로 내보낸다(배열은 그래프가 바뀔 때마다 새 객체라 내용이 같아도 통지된다).

### 프라이버시 모드 (2026-10-13)
- 스위치는 `PrivacyModeService.enabled` 하나다. 이름이 비슷한 `PrivacyService`(마이크/카메라/화면 공유 감지)와는 무관하다. 켜는 곳은 퀵 액션 타일, `quickshell:privacy-mode`(SUPER+SHIFT+P), Settings → Lock & Privacy → Privacy. **화면 공유를 감지해 자동으로 켜지 않는다** (사용자 결정). 패널을 닫았을 때는 접힌 바의 `eye-off`가 유일한 표시다.
- 쉘이 직접 그리는 것: 알림은 `NotificationService.summaryText()` / `bodyText()` / `contentHidden`을 거친다(앱 이름만 남기고 제목·본문·첨부 사진을 숨긴다) — **알림을 그리는 곳을 새로 만들면 `notification.summary`/`body`를 직접 읽지 말 것.** 클립보드는 행 미리보기와 미리보기 창, 미디어는 `MediaVinyl`/`MediaLpPanel`/`MediaCoverPanel`의 `concealed`(제목·아티스트·커버·가사; 잠금 화면도 `MediaLpPanel`이라 같이 가려진다), Overview의 Wi-Fi 상태는 SSID 대신 "Connected". Wi-Fi/블루투스 **목록 페이지는 가리지 않는다** — 고르려고 여는 페이지라 이름을 지우면 쓸 수 없다.
- **창 가림막(`covers`)**: 다른 프로그램 창의 일부를 덮는 규칙 `{ appClass, title, left, right, width, top, bottom, height }`. 축마다 셋 중 둘만 쓰고 나머지는 -1이다(양쪽 inset = 창과 함께 늘어남, inset 하나 + 크기 = 고정 폭 띠). `title`은 창 제목 부분 문자열이고 "특정 페이지"를 구분하는 유일한 수단이다(쉘은 창 안을 볼 수 없다). 영역은 Settings의 Add → slurp 드래그로 만든다(`startPick()`; 포인터 드래그라 자동 검증 불가, Settings는 닫혔다가 다시 열린다).
- **가림막은 기본적으로 캡처에서만 보인다** (사용자 요청, 2026-10-13). 사각형마다 아무것도 그리지 않는 투명 레이어(`quickshell-privacy-share-cover`, Overlay)를 하나씩 띄우고, `window-rules.lua`의 레이어 룰이 그 네임스페이스에 `no_screen_share`를 건다. Hyprland는 공유에서 제외된 레이어를 캡처에 **그 크기의 검은 상자**로 그린다(실측: 완전히 투명한 레이어도 grim 출력에 검은 상자로 남는다). 내 화면에는 아무것도 없으므로 사용자는 자기 창을 그대로 본다. 레이어 전체가 상자가 되므로 사각형 하나에 서피스 하나여야 한다. **grim 스크린샷도 캡처라서 검게 찍힌다** — 이 가림막은 스크린샷으로 "안 보임"을 확인할 수 없고, 반대로 스크린샷에 검은 상자가 있으면 동작하는 것이다.
- 내 화면에서도 덮는 것은 옵션이다(`coversOnScreen`, Settings의 "Cover on This Screen Too"). 그때는 `PrivacyCovers.qml`의 Top 레이어(`quickshell-privacy-cover`)가 불투명하게 그린다. **같은 레벨의 레이어는 매핑된 순서대로 쌓인다** (실측 2026-10-13, 버리는 설정: 먼저 매핑된 쪽이 아래이고, 앵커를 바꿔 1×1 → 전체 화면으로 키워도 순서는 그대로다). 그래서 `shell.qml`에서 `center`보다 **앞에** 선언하고 절대 unmap하지 않는다 — 할 일이 없으면 구석의 1×1로 줄어든다. `visible`로 껐다 켜거나 선언 위치를 뒤로 옮기면 가림막이 상단바·컨트롤 센터 위를 덮는다. 확인은 `hyprctl layers`의 나열 순서(위에 적힌 것이 아래). **`PrivacyCovers.qml` 안의 구조를 바꾸는 라이브 리로드는 이 레이어만 새로 만들어 바 위로 올린다** — 쉘을 다시 시작해야 순서가 돌아온다.
- 창 위치는 `hyprctl -j clients` + `monitors` 스냅숏으로 구한다. Hyprland는 창 드래그·분할 리사이즈에 이벤트를 내지 않으므로 가려진 창이 화면에 있는 동안만 250ms로 폴링하고, 그 밖에는 `rawEvent`마다 한 번 읽는다. IPC는 애니메이션 중인 위치가 아니라 목표 위치를 주므로 직전 사각형을 500ms 남겨 둔다(`staleRects`).
- **한계**: 창 하나만 공유하는 화면 공유에 검은 상자가 들어가는지는 확인하지 못했다(모니터 캡처에서만 실측). 화면 위 불투명 가림막은 진짜 fullscreen 창 위에는 안 보인다(Top 레이어는 바와 같이 숨는다). 워크스페이스 오버뷰가 열려 있는 동안은 꺼진다(`suspended` — 오버뷰는 창을 다른 자리에 그린다). 플로팅 창끼리는 겹침 순서를 알 수 없어 가림막이 위에 있는 창까지 덮는다(타일 위의 플로팅과 special 워크스페이스 창은 정확히 오려낸다).

### 벽지 선택기: Board / Classic (2026-10-19)
- Settings → Wallpaper → **Picker Style**(`Preferences.wallpaperPickerStyle`, 기본 `board`)이 `toggleWallpaperPicker()`가 무엇을 열지 정한다. Classic = 기존 `WallpaperPicker.qml`(그대로), Board = `WallpaperBoard.qml` + `WallpaperBoardCurtain/Photo/Stack`, `WallpaperViewfinder`, `KeycapHintRow`. 사양·계약은 `plans/wallpaper-board-implementation.md`, 승인된 목업은 `~/Documents/wallpaper-picker-mockups/round2/`.
- **Board는 퇴장 애니메이션 예외다** (`WorkspaceCamera`와 같은 이유): 불투명 오버레이이고 첫 프레임과 마지막 프레임이 실제 화면(벽지 + 창별 `ScreencopyView` + 바 알약 캡처)과 같다. 네임스페이스 `quickshell-wallpaper-board`에 `window-rules.lua`의 `no_anim` 규칙이 걸려 있다 — 빼면 매핑/언매핑 때 깜빡인다.
- 창 정보는 열 때 한 번 `hyprctl -j` 스냅숏으로 읽는다. 스냅숏이 안 끝나면 1.5초 워치독이 `closeImmediately()` 한다 — 전체 화면 Exclusive 키보드 오버레이라 걸리면 사용자가 갇힌다. `capturing`/`opening` 중 Esc도 닫기다.
- 보드의 사진 = 즐겨찾기(핀, 최대 18 = 칸 수). 하단은 **서랍**(2026-10-20): Recent + `/usr/share/wallpapers` 하위 폴더 + Online이 전부 `WallpaperBoardFolder`(마닐라 폴더) 한 줄로 놓이고 넓으면 옆으로 스크롤된다(`drawerScroll`, 휠·쉐브론·키보드). 예전 더미(`WallpaperBoardStack`, 최대 7개)는 이름순으로 잘려 Warm·Night 등이 아예 안 보였다. 폴더를 열면 **밀착 인화지**: 보드 위 격자(`sheetCell`, 1080p에서 6×4 = `pageSize` 24장)에 원래 크기 인화로 깔린다 — 예전 8장 부채꼴은 73장 폴더가 10페이지였다. 딜·스윕·개더 애니메이션은 부채꼴 것을 그대로 쓰고(`fanItems`/`pageEntries`/`fanCards` 이름도 유지), 한 페이지 딜이 ~320 ms가 되게 `dealStagger`를 줄인다. 키보드: 보드나 인화지 맨 아래에서 ↓ → 서랍(`focusKind: "stack"`, focusPath = 폴더 id), ←→ 폴더 이동(폴더가 열려 있으면 바로 그 폴더로 바꿔 펼침), ↓/↵ 열고 첫 장으로, ↑ 인화지/보드로 복귀. 위치는 `Preferences.wallpaperBoardPositions`(창 픽셀 좌표). 썸네일은 `scripts/wallpaper-thumbs.sh`가 `~/.cache/quickshell/wallpaper-thumbs/`에 480×270으로 만든다(5K PNG를 매번 디코드하지 않으려고).
- MultiEffect `blur`는 CSS `blur(Npx)`보다 훨씬 약하다(CSS 값은 표준편차). 목업의 12px는 `wallpaperBoardBackdropBlur: 40`(blurMax 64)으로 옮겼다 — 12로는 화면에서 거의 안 보였다.
- **셔터(`WallpaperShutter.qml`)는 보드 루트에, `surface` 밖에 둔다.** 실제 상단 바는 `surface`에 뚫린 바 모양 구멍으로 비쳐 보이므로, 셔터가 `surface` 안(예전 뷰파인더 내부)에 있으면 바와 키 힌트가 셔터 위로 보인다. 날은 `shaders/wallpaper-shutter.frag` 셰이더가 그린다(Rectangle 날 버전은 다각형 구멍·순환 겹침이 끊기는 자리 때문에 싸 보였다). 픽셀마다 덮는 날들 중 가장 반시계 방향 날을 맨 위로 둬서 끊김 없는 바람개비가 되고, 날 가장자리는 휘어 구멍이 둥글며, 닫히며 38° 돈다. `.frag` 수정 후 `/usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o wallpaper-shutter.frag.qsb wallpaper-shutter.frag`로 다시 빌드(GLSL 1.20 대상이라 `%` 금지). 화면 밖 테스트는 `QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl QT_QPA_PLATFORM=offscreen`이어야 셰이더가 그려진다(기본 offscreen은 software 백엔드). 열림 정도는 여전히 `WallpaperViewfinder.irisOpenness`가 몬다.
- **서랍 폴더 Repeater의 모델은 `stackIds`(폴더 id 배열)이고, 폴더 집합이 실제로 바뀔 때만 다시 대입한다** (2026-10-21). `stackList`는 인덱스·Wallhaven 결과 같은 비동기 소스가 도착할 때마다 새 배열로 다시 만들어지는데, 그걸 그대로 모델로 쓰면 Repeater가 폴더를 전부 다시 만들어 첫 열기 때 폴더가 애니메이션 없이 툭 나타났다. 열린 뒤에 새로 생긴 폴더는 `Component.onCompleted`에서 스스로 `enter()`한다.
- 보드가 열린 채 오버뷰(SUPER+R)를 부르면 보드의 퇴장이 끝난 뒤에 오버뷰를 연다(`shell.qml`의 `workspaceCameraAfterBoard`) — 불투명한 보드 아래에서 줌아웃이 먼저 끝나 건너뛴 것처럼 보였다. 오버뷰가 열린 채 보드를 부르면 반대로 오버뷰 줌인이 끝난 뒤 보드를 연다(`boardAfterWorkspaceCamera`). 온라인(Wallhaven) 인화는 썸네일이 내려받아질 때까지 폴더 안에 숨겨 두었다가 자기 `ownDeal`로 폴더에서 딜된다(`fanSlot.revealed`) — 덱 딜과 곱해지므로 닫을 때는 함께 폴더로 돌아간다. 폴더를 닫으면 포커스는 열기 전 자리(`focusBeforeFan`: 드로어의 그 폴더, 또는 그 핀)로 돌아가고, 포커스 링은 사진의 배율·들림(`focusGeom.scale`/`lift`)을 따라간다.
- **`KeycapHintRow`는 실제 키 상태를 그린다** (2026-10-21): 키 누름에 `press(label)`, 뗌에 `release(label)`(자동 반복 뗌은 무시). 뗌이 따라오지 않는 계기(클릭, 글로벌 단축키)만 `flash(label)`. 꺼진 색은 `"transparent"`가 아니라 알파 0인 액센트 — 투명 검정에서 보간하면 어두운 회색을 지난다. 쓰는 곳: 보드, 오버뷰(`WorkspaceCameraHint.pressKey/releaseKey` — 부모의 press/release와 이름이 겹치지 않게), 잠금 화면.
- **보드가 열려 있는 동안 상단바 레이어는 Overlay로 올라간다** (2026-10-21, `WallpaperBoard.barRaised` → `center`의 `WlrLayershell.layer`). 레벨을 바꾼 레이어는 Hyprland가 새 레벨의 맨 위에 붙이므로(실측) 바가 보드 위에 그려지고, 바 블러가 보드 내용을 같은 프레임에 흐린다. 예전 방식(바 모양 구멍)은 서로 다른 서피스라 tuck 슬라이드 중 구멍과 바가 한 프레임씩 어긋나 가장자리가 잘리고, 블러도 보드가 아니라 그 밑의 실제 데스크톱을 흐렸다. 구멍은 셔터가 닫힌 뒤(`shutterCovered`, 바가 Top으로 내려감)에만 켜진다. 다른 오버레이가 열리며 보드를 닫을 때도 `close()`의 애니메이션 퇴장을 쓴다(`closeImmediately()`는 그 경로에서 빠졌다); 닫히는 동안 보드는 키보드를 놓고 바는 제자리로 돌아온다.
- 사진을 전체 화면으로 보는 동안 바는 `CenterBar.tuckedAway`(= 보드 `barTucked` = `liftActive && !shutterCovered`)로 위로 빠진다(`tuck` 0..1, 나갈 때 InBack, 돌아올 때 OutBack). 적용 시 셔터가 완전히 닫히면(`shutterCovered`) `centerBar.snapHome()`이 애니메이션 없이 제자리로 돌려놓는다. 알림 토스트는 xdg 팝업이라 셔터(Overlay)보다 아래로 내릴 수 없으므로, 셔터가 화면에 있는 동안(`shutterActive`) `NotificationToast.heldBack`으로 숨기고 그 사이 도착한 알림은 쌓아 뒀다가 셔터가 다 열리면 띄운다. transform이 아니라 `y`를 바꾼다 — 바 창의 입력/블러 마스크와 보드의 바 구멍(`barRect`)이 모두 `centerBar.y`를 읽기 때문. 바 창은 화면 맨 위(y 0)에서 시작하고 바가 창 안에서 `y: padRow`에 있다(창 `margins.top`을 쓰면 빠지는 바가 그 선에서 허공에 잘린다). 그래서 창 높이와 `exclusiveZone`에 `padRow`를 더했다 — Hyprland는 예약 영역에 margin을 더하므로 예약값은 그대로 54. 보드 포커스 링은 나타날 때 미끄러지지 않고 제자리에서 페이드인한다(진입 시 0,0에서 날아오던 문제). 핀 반짝임은 원형 마스크로 자른다(`clip`은 사각형이라 대각선이 핀 밖으로 보였다). 보드 사진 쌓임 순서는 `raisedPaths`(마지막으로 포커스/운반한 순서)로 정한다 — 포커스가 떠나도 내려가지 않아야 겹친 사진이 툭 덮는 일이 없다. 포커스된 사진은 그림자만 길어지고 크기는 그대로(링이 원래 크기로 그려짐). 방향키 이동은 사진 크기로 나눈 오프셋 기준 45° 원뿔 안에서 먼저 고른다. Inspect에서 넘길 때 나가는 사진(`slideOutImage`)은 이미 디코딩된 이미지(full, 아니면 thumb — sourceSize까지 맞춰 픽스맵 캐시에서 동기로 Ready)만 받고, 다음 사진이 Ready가 될 때까지 덮고 있는다(fallback 1.2 s). 디코딩 전 사진을 넘기면 빈 레이어 사이로 보드가 비쳤다. 인스펙트 중엔 사진 아래 검은 바닥층이 있고, 좌우 `prefetchReach`(3)장을 (팔레트 샘플·이미지 정보도 가까운 순으로 큐 앞에) 숨은 Image 슬롯에 미리 디코딩한다(url·sourceSize·fillMode를 liftFull/liftThumb와 똑같이 해야 캐시 적중). 슬롯은 창 안에 남는 경로를 계속 쥔다 — 참조가 끊기면 풀사이즈 픽스맵은 캐시에서 바로 밀려난다.
- **셔터 전에 색을 미리 뽑아 둔다.** 사진을 들어 보는(inspect) 순간 `WallpaperService.queuePalette()`가 `gaia-extract-accent.sh`를 셸의 동적 액센트와 똑같은 인자로 돌려 출력 전체(`raw`)를 캐시한다. 적용 시 `shell.qml`의 `applyWallpaperAccent()`는 캐시가 있으면 그걸 바로 쓰고(조리개가 닫힌 동안 색이 바뀜), 아직 돌고 있으면 `paletteSampled`를 기다리며, 둘 다 아니면 예전처럼 새로 샘플링한다(큰 PNG는 약 0.6초). 캐시 키에 모드·기준색·스킴이 들어 있어서 설정이 바뀌면 캐시는 자동으로 무효가 된다. 단, Auto 스킴에서 새 벽지 때문에 밝기 톤이 뒤집히면 그 스킴으로 한 번 더 샘플링한다(미리 뽑아 둔 캐시는 이전 스킴 기준).
- `hyprctl reload`(파일 저장 시 자동 리로드 포함)는 셸이 런타임에 넣은 창 테두리 액센트·블러를 파일값으로 되돌린다 → `shell.qml`이 Hyprland `configreloaded` 이벤트에서 다시 넣는다(런타임 `hl.config`/`hl.layer_rule`은 이 이벤트를 안 내므로 루프 없음). **블러 끄기(`Preferences.blurEnabled` 스위치 — 강도와 별개, Strength 0%는 가장 약한 블러일 뿐)는 전역 `decoration.blur.enabled = false`만으로 안 된다** — `window-rules.lua`의 `blur-quickshell` 레이어 룰이 셸 레이어를 계속 블러한다. `Settings.blurLayerRule()`이 같은 이름으로 룰을 재선언해 끈다(필드를 window-rules.lua와 맞출 것). Strength 슬라이더 = 패스당 크기(`2 + strength/10`), Passes 버튼(None 1 / Low 2 / Medium 3 / Strongest 4) = `Preferences.blurPasses`. Opacity(`panelOpacity`, 50 = 튜닝값)는 패널과 카드에 같이 걸리되 카드는 50 아래에서만 같이 옅어진다. 50 위나 Classic에서는 카드 알파를 유지하고, 다크 다이내믹 카드(패널과 같은 surface)는 패널이 불투명해질수록 밝아진다(`AppTheme.darkCardSurface`). 안 그러면 불투명 패널 위에서 카드가 패널과 같은 색이 된다. 값 변경은 끄고-켜기 없이 바로 넣는다 — CompositorConfig의 damage 창이 블러도 다시 그린다(끄고-켜기는 잠깐 블러가 사라지는 깜박임만 만들었다). 다이내믹 액센트가 켜져 있으면 `AppTheme.colorScheme`은 `themeColorScheme`(샘플된 팔레트의 스킴)을 따른다 — 모드를 바꿔도 새 샘플이 올 때까지 이전 팔레트를 유지하고, 샘플 실패 시에만 선택한 모드의 기본 템플릿으로 간다. UI 스타일도 같다: 샘플러에 `--style liquid|classic`을 넘기고(미리보기 캐시 키에도 포함), Classic은 패널이 불투명하므로 표면색을 벽지 톤과 무관하게 정하고 대비를 표면 하나에 대고 잰다(`panel_alpha = 1`). 스타일을 바꾸면 샘플이 올 때까지 `themeUiStyle`이 이전 스타일을 유지한다(`Preferences.dynamicAccentStyle`).

- **온라인 소스 (2026-10-21, `OnlineWallpaperService.qml` + `scripts/wallpaper-online.py`, 계획 `plans/wallpaper-online-sources.md` 1·2단계)**: 소스 10개(Wallhaven·Commons·Openverse·Cleveland·Bing·Spotlight·Picsum·APOD, 키가 있어야 보이는 Unsplash·Pexels) + All. 네트워크·파싱은 전부 헬퍼(stdlib, `python3 -I scripts/test_wallpaper_online.py`)가 하고 정규화된 JSON 한 개를 낸다(`--fit screen|landscape|any`, `hidden` = fit으로 빠진 수, `page` = 원본 페이지, `suggest` = Wikipedia 철자 제안). QML은 요청마다 Process를 하나씩 만들고(세대 번호로 낡은 응답 무시) All은 소스별 라운드로빈으로 섞되 `entries`는 뒤에 붙이기만 한다(첫 배치는 전원 응답 또는 2.5초). **`search()`는 `busy` 동안 장부(세대·activeIds·states)를 먼저 다 바꾼 뒤에야 `entries`/`query` 등 알림 가는 값을 대입한다** — 반대 순서였을 때 `entries = []`의 동기 알림으로 보드가 재진입 `loadMore()`를 불러 낡은 소스를 새 세대로 요청했다. 키는 `Preferences.wallpaperOnlineKeys`를 Process `environment`로만(argv 금지), 소스 끄기 `wallpaperOnlineDisabled`, fit `wallpaperOnlineFit` — Settings → Wallpaper → Online Sources. 결과의 `path`는 저장될 자리(`/usr/share/wallpapers/<소스 폴더>/<source>-<id>.<ext>`, 색인이 maxdepth 2)이고 저장 전(`isPending`)엔 `WallpaperService.thumbFor`/`fileUrl`이 원격 URL을 준다(Wikimedia는 빈 UA를 403으로 막지만 Qt 기본 UA는 통과). 느린 소스: Openverse 첫 호출 10초+, APOD ~18초(DEMO_KEY 시간당 30회).
- **온라인 탐색 패널 = Settings 창의 변형 (2026-10-21, `WallpaperBrowser.qml`)**: SUPER+CTRL+W(`quickshell:wallpaper-browser`, 키 id `wallpaper_browser`) 또는 보드 서랍의 Online 폴더(보드가 `onlineBrowserRequested()` → shell이 보드를 닫은 뒤 `browserAfterBoard`로 연다). Settings의 `mode`("settings"|"browser")에 따라 패널이 730×640 ↔ `Tokens.wallpaperBrowserWidth/Height`(1440×820)로 바의 확장 곡선(`durBarExpand`/`easeEmphasis`/`overshootBar`, 접힐 때 `durBarCollapse`)을 따라 변형된다. 서피스는 최대 크기로 고정, 입력 마스크는 패널 사각형 Region. Settings 내용은 고정 730×640 레이어로 페이드되고 브라우저는 처음 열 때 Loader로 만들어 유지. **사용자 결정: Settings 안에는 탐색 패널로 가는 버튼·검색 항목을 두지 않는다**(컨트롤 센터처럼 별도 진입) — 반대 방향(레일 ⚙ → Wallpaper 페이지 Online Sources, `openSettingsPage`)만 있다. 패널 열린 채 `toggleSettings()`는 Settings로 되돌아가는 변형이다. 보드의 `/` 검색은 로컬 라이브러리만 찾는다. **카드·히어로의 둥근 모서리는 `shaders/rounded-image.frag`(ShaderEffect 하나)로 그린다 — 카드마다 `layer` + `OpacityMask`(오프스크린 버퍼 2개)를 쓰던 버전을 올린 직후 i915 GPU hang(`QSGRenderThread … context reset`, GuC 엔진 리셋 실패 → 칩 리셋)으로 Hyprland가 `beginSimple` assert로 죽었다(2026-10-21 20:22, 원인 확정은 못 함). 큰 이미지는 어디서도 원본 크기로 디코딩하지 말 것(Spotlight 썸네일 = 3840 원본이었다 → 헬퍼가 480px 사본을 `~/.cache/quickshell/wallpaper-online/thumbs/`에 만든다).** 크래시 뒤 Hyprland가 다시 뜨면 qscamera 플러그인이 안 올라와 있을 수 있다(`hyprctl plugin list`) — 그러면 오버뷰가 폴백 모드로 바 아래부터 그려져 상단 띠에 블러가 빠진다. 헬퍼 응답 캐시(일반 20분, Bing/Spotlight 6시간, 태그·철자 7일, `--no-cache`). 정렬 변경은 그 소스만 `refreshSource()`(`sourceReset` 신호로 패널 모델에서 그 소스 행 제거). 태그 필터(3단계, 계약 9–11): 주제 칩(`--topic`, 지원 안 하는 소스는 `unsupported` → 레일에서 흐리게 "—"), 미리보기의 사진 태그(Wallhaven 상세 API/Openverse) → `searchTag()`가 Wallhaven에 `q=id:<tagId>` 정확 검색.

- **자르기·삭제 (2026-10-21, 계획 `plans/wallpaper-crop-delete.md` 1·2단계)**: **자르기는 비파괴다** — 라이브러리에 파일을 새로 쓰지 않고 `Preferences.wallpaperCrops`(`{원본 경로: {x,y,w,h,iw,ih}}`, EXIF 방향 적용 후 픽셀; `remapPaths()`가 같이 옮긴다)에 범위만 저장한다. awww에는 임의 영역 자르기가 없어서(0.12.1: `--resize crop` + 9방향 gravity뿐) 표시용 사본을 `~/.cache/quickshell/wallpaper-crops/<sha1(path+mtime+rect)>.jpg`(+`-thumb.jpg`)에 렌더한다. `WallpaperService.displayPath()/displayUrl()/thumbFor()`가 그 사본을 주고(`cropRevision`으로 바인딩 갱신), **`lastWallpaperPath`는 원본 경로**로 남는다 — 정체성은 원본, 그리는 곳(awww, 잠금 화면, 오버뷰 배경, 보드 인화, 액센트 샘플러)은 shell.qml의 `displayWallpaperPath`/`displayPath`. 팔레트 캐시 키에 크롭 키가 들어 있다(`mode\tbase\tscheme\tstyle\t<cropKey>\t<path>`, path가 마지막 필드). 범위를 정하는 때: 온라인 사진을 받을 때(패널 S/A, `needsCrop` = 가로/세로 < 1.6), 크롭 없는 사진을 보드 셔터로 적용할 때, inspect에서 `C`(위치 재지정, 적용은 안 함 — 현재 벽지를 다시 잘라도 awww는 다음 적용 때까지 예전 범위). 보드에서 `Del` → 확인 카드(테마 색, 경고색 버튼 글씨는 대비로 고름) → `↵`이면 `WallpaperService.trash()`(`gio trash`, 현재 벽지는 거부). `refreshIndex()`는 진행 중에 다시 불리면 끝난 뒤 한 번 더 돈다(`indexRerun`).

### 벽지 정리기: Light Table (2026-10-20)
- SUPER+SHIFT+W(`quickshell:wallpaper-organizer` 글로벌, 키 id `wallpaper_organizer`) / Settings → Wallpaper → Organize Library. 사양·계약은 `plans/wallpaper-organizer-implementation.md`, 목업은 `~/Documents/wallpaper-organizer-mockups/round1/`. 루트 `WallpaperOrganizer.qml`(상태 머신 + 정리 계획 + 책상) + 단계별 뷰 `WallpaperOrganizer*View.qml`(Loader로 테이블 위에 로드) + 부품 Slide/Box/Tape/Loupe. 실제 파일 작업은 전부 `scripts/wallpaper-organize.py`(scan/report/apply/undo, `gio trash`만, 저널) — `WallpaperOrganizerService`가 실행한다. 테스트: `python3 -I scripts/test_wallpaper_organize.py`(실제 라이브러리 대신 `~/.cache`의 가짜 벽지 폴더 사용).
- **Confirm 전에는 디스크를 건드리지 않는다.** 적용 후 `remapPaths()`가 Preferences의 모든 벽지 경로 키(현재 벽지, 즐겨찾기, 최근, 컬렉션, 보드 위치)를 새 경로로 바꾼다 — 벽지 경로를 저장하는 키를 새로 만들면 여기에도 추가할 것. 마지막 저널은 `wallpaperOrganizerLastJournal`에 저장된다(Undo 버튼).
- 책상은 테마와 무관하게 항상 어둡다 — 글자·액센트 색을 테마에서 받지 않는다(잠금 화면과 같은 이유). Board처럼 퇴장 애니메이션 예외이고 `quickshell-wallpaper-organizer`에 `no_anim` 레이어 룰이 있다.
- 바인딩 안에서 호출되는 함수(`inboxPaths()`, `nameMap()`)는 알림이 가는 프로퍼티에 캐시를 쓰면 바인딩 루프가 난다 — `memo` 객체를 제자리에서 바꾼다.
- **Clean의 항목들은 슬라이드를 공유한다**(닮은꼴 쌍 111개 중 46장이 여러 쌍에 등장). 뒤 항목의 "둘 다 유지"가 앞 항목의 X를 풀어버리지 않도록, 누가 X를 쳤는지 `viewMemory.cleanOwner`(path → 항목 키)에 기록한다. 다른 결정(다른 쌍, 정확한 중복의 기본 X)으로 이미 휴지통행인 슬라이드가 들어 있는 쌍/단일 항목은 비교 대상에서 빠진다 — 판정은 루트 `cleanSettled()` 하나로, Clean의 건너뛰기·"Pair N of M"와 Summary 더미 개수가 같이 쓴다. 휴지통으로 보낼 수 없는 파일(보호 파일·현재 벽지)에는 X를 그리지 않는다. X는 그렸는데 실제로는 남는 경우가 "Confirm해도 휴지통에 안 들어감"으로 보고됐다. 같은 이유로 백엔드는 보호 파일을 `lowRes`/`broken`에서 빼고, 양쪽 다 보호 파일인 닮은꼴 쌍도 뺀다.
- Slide의 O/X: 빈 `ShapePath`도 RoundCap 점을 0,0에 찍는다 — 표시별로 Shape를 분리한다. 원에 점마다 노이즈를 넣으면 울퉁불퉁한 다각형이 된다(저주파 흔들림만 쓴다). 표시가 다 그려진 것을 보여준 뒤 넘어가도록 Triage 자동 진행(450ms) > 표시 애니메이션(260ms)을 유지한다.

### settings.json 저장
- 저장값의 소유권은 `components/Preferences.qml`에 있다. 키를 추가할 때 `defaults`, `schema`, 프로퍼티 한 줄을 함께 추가한다.
- 변경 신호는 스키마 키를 순회해 연결하므로 `on<Prop>Changed` 저장 누락은 발생하지 않는다. `shell.qml`은 읽기 전용 미러만 두며 값은 `Preferences`에 쓴다.

### 사운드 (2026-10-19)
- 소리는 `SoundService.play("<이벤트>")`로만 낸다. 이벤트→파일 매핑, 카테고리(alerts/system/feedback) 토글, DND, 이벤트별 간격, 리로드 직후 3초 가드가 전부 거기 있다. 새 소리는 `events` 표에 추가할 것 — `canberra-gtk-play`를 직접 부르지 말 것(`scripts/`의 볼륨 키 스크립트만 예외).
- 설정은 Settings → System → Sounds (`Preferences.soundsEnabled` 외 3개). Presence Lock 폰의 BT 연결은 일부러 소리에서 제외한다.

### 컨트롤 센터 캘린더 (2026-09-09)
- `date`(살아있는 시계)와 `monthOffset`(사용자가 넘긴 위치)은 분리한다. "오늘" 표시는 **`showingToday`(offset 0)일 때만** 그린다 — 안 그러면 내년 3월 9일에도 마커가 붙는다.
- 월 이동은 `new Date(year, month + offset, 1)`로 정규화한다. 12/-1 롤오버를 손으로 계산하면 연도 off-by-one이 난다.
- 컨트롤 센터가 열릴 때마다 `returnToToday()`를 호출한다(`ControlCenter.active` ← `CenterBar.controlCenterOpen`). 3일 전에 넘겨둔 달이 그대로 뜨는 건 기능이 아니라 버그다.
- 월 라벨 자체가 "오늘로 복귀" 버튼이다. 별도 컨트롤을 안 만들려는 것이고, offset 0일 때는 비활성(눌러도 할 일이 없는 버튼을 두지 않는다).

### 야간 조명 / DND (2026-09-09)
- 야간 조명은 **hyprsunset(CTM)**으로 구현한다(2026-10-14, `assets/night-light.sh` + `NightLightService`). 이전의 `decoration:screen_shader` 방식은 합성된 프레임 자체를 물들여서 **화면 공유·스크린샷에도 따뜻한 색이 섞여 나갔고**, 페이드를 위해 damage tracking/vfr을 끄는 우회가 필요해 전환이 거칠었다. CTM은 스캔아웃에만 적용되므로 캡처는 원본 색이다. 따라서 grim 스크린샷으로는 야간모드가 안 보인다(정상).
- 스크립트는 `execDetached`로 돌고(리로드에 안 끊김) hyprsunset 데몬을 필요할 때 띄운다. 페이드는 12단계 smoothstep(약 0.6초)이며 현재 온도를 `$XDG_RUNTIME_DIR/quickshell-nightlight-temp`에 기록해 새 호출이 중간부터 이어받는다. 끄기는 6500K까지 올린 뒤 `identity`. `tintRed/Green/Blue`는 4000K의 곱셈값(1/0.807/0.651)이고 스크립트의 `warm`과 맞춰야 한다. 셸 시작 시 옛 셰이더를 한 번 비운다(컴포지터가 셰이더를 유지하므로).
- **Hyprland 설정 `render.non_shader_cm = 1` 필수**(`~/.config/hypr/configuration/misc.lua`). 기본값(3)은 행렬을 렌더 셰이더에서 적용해 damage된 영역(커서 아래 등)만 바뀐다. 1이면 디스플레이 CTM이라 전체가 한 번에 바뀌고 캡처에도 안 들어간다. 단, CTM은 프레임과 함께 커밋되므로 유휴 화면(`debug:vfr`)에서는 반영이 지연되고, **행렬만 바뀐 커밋은 plane damage가 없어서 Intel eDP(PSR 추정)가 다시 그려진 영역만 새 색으로 갱신한다**(커서를 움직여야 바뀜). → 스크립트가 전환 동안 `vfr=false` + `damage_tracking=0`으로 매 프레임 전체를 그리게 하고 끝나면 true / 2(기본값)로 복구한다. 이 둘 중 하나만으로는 해결되지 않았다(2026-10-14 실측). 그래도 재발하면 `i915.enable_psr=0` 커널 인자가 마지막 수단. 전환은 Hyprland 자체 `ctm_animation`에 맡기는 게 기본(`NIGHT_LIGHT_STEPS`로 단계 수 변경 가능).
- **화면에 이미 그려진 픽셀을 바꾸는 런타임 컴포지터 옵션은 전부 `CompositorConfig.apply("hl.config({...})")`를 거친다.** 직접 `hyprctl eval`을 부르지 말 것. Hyprland는 손상(damage)된 영역만 다시 그리는데 Lua API로 옵션을 바꾸는 것은 아무것도 손상시키지 않아서, 새 값이 "마침 다시 그려지는" 영역에만 적용되고 나머지는 옛 픽셀을 유지한다 — 야간모드를 켠 직후 화면이 찢어져 보이다가 마우스를 움직이면 정상이 되는 증상이 이것이다. 블러도 같다.
- **`hl.dsp.force_renderer_reload()`만으로는 부족하다** (실제로 시도했고 증상이 줄기만 했다). 이건 다음 tick에 모니터 리로드를 예약하는데 `hl.config`도 마찬가지라, 옵션이 아직 안 들어간 프레임에서 전체 손상이 소비되면 그 재렌더는 헛수고가 된다. `CompositorConfig`는 대신 **`debug:damage_tracking`을 0으로 내렸다가 250ms 뒤 2로 복구**한다 — 그 구간의 모든 프레임이 출력 전체를 다시 그린다. `force_renderer_reload()`는 *유휴 화면에서 프레임 자체가 스케줄되게* 하는 용도로 같이 남겨둔다.
- 복구값 2는 **읽어오지 않고 상수로 박는다.** 라이브 값이 0인 경우는 이전 셸이 그 구간 안에서 죽었을 때뿐이고, 그걸 읽어 저장하면 고장난 상태가 영구히 고착된다. `~/.config/hypr` 어디에도 이 옵션을 설정하지 않는다.
- **동작만 바꾸는 옵션(`cursor:no_warps`)은 여기를 거치지 말 것.**
- **`CompositorConfig.apply(expr, holdMs)`의 두 번째 인자**로 애니메이션되는 변경은 더 긴 damage 창을 요구할 수 있다. 창은 재시작 타이머가 아니라 **마감시각(`holdUntil`)**으로 관리한다 — 짧은 호출이 긴 호출의 창을 잘라먹지 않도록.
- **`mapToGlobal`은 컨트롤 센터가 닫혀 있을 때 엉뚱한 좌표를 준다.** 본문은 접힌 상태에서도 최종 크기로 레이아웃되고 뷰포트 clip으로만 가려지므로, 좌표를 재려면 반드시 패널이 열린 뒤에 찍을 것(실측: 닫힘 1120,206 / 열림 1114,250).
- **`clip: true`는 둥근 모서리가 아니라 바운딩 사각형으로 자른다.** 슬라이더 채움이 10% 이하일 때 Qt가 모서리 반경을 자기 높이의 절반으로 클램프해 트랙보다 각진 모서리가 되고, 그게 알약 윤곽 밖으로 삐져나왔다. 트랙에 `layer.enabled` + `OpacityMask`(마스크는 형제 Rectangle, 마스킹 대상 레이어의 자식이면 안 됨)를 걸어야 실제로 막힌다.
- DND는 토스트만 막고 알림 자체는 계속 수신·기록한다(사이드패널 목록에 남는다). 상단바 `NotificationButton`이 `bell-off`로 바뀌는 게 패널을 다 닫았을 때 유일한 표시다.

### 다이내믹 액센트 (2026-09-09)
- 샘플링은 `gaia-extract-accent.sh` (2026-10-14 재작성: bash 껍데기 + 내장 `python3 -I`, 표준 라이브러리만). 색 연산은 전부 **OKLab/OKLCH**에서 한다. 출력 키·CLI는 예전과 같고 `blur*` 4개와 `baseMode`가 추가됐다. 구·신 비교표와 측정 스크립트는 `~/Documents/accent-sampling-compare/`.
  - **대비 기준 배경과 light/dark 판정은 벽지 전체가 아니라 패널이 놓이는 상단 중앙 영역**(16:9 기준 x 0.30, y 0, w 0.40, h 0.45, `--region`으로 변경)에서 잰다. 전체 평균으로 재던 시절엔 패널 뒤 실제 배경 기준으로 액센트 대비 통과가 42장 중 23장뿐이었다(새 방식 40장).
  - 클러스터(k-means 24)의 채도는 **구성 픽셀 C의 평균**이다 — 중심점의 C는 평균을 내며 회색 쪽으로 깎인다.
  - 밝기를 옮길 때(`with_lightness`) **채도를 줄이지 않는다**: 상대 채도(그 L·hue에서의 최대 C 대비 비율, 상한 0.88)를 유지하되 원래 C보다 낮아지면 원래 C를 쓰고, 색역만 C를 깎을 수 있다. 파랑은 밝을수록 색역이 좁아서 상대 채도만 유지하면 회색이 된다.
  - 대비 보정 방향: 배경 Y < 0.18이면 밝히기만, > 0.45면 어둡게만, 그 사이는 밝히기 우선. 가까운 쪽을 고르던 방식은 어두운 패널 위에 남색 액센트를 만들었다.
  - 최소 채도 바닥은 `minSat / 680`(rainbow C ≥ 0.103) — 예전 RGB max−min 기준을 들어올렸을 때의 체감 선명도에 맞춘 값.
  - **베이스 Auto** (`dynamicAccentBaseColor === "auto"`): 패널 영역의 C 가중 평균 hue로 L 0.27(어두움)/0.25(밝음), C ≤ 0.032인 베이스를 만든다. 해석된 값은 출력 `base`로 오고 `dynamicAccentResolvedBaseColor`(저장 안 함)에 담겨 Settings의 hex 칸에 흐리게 표시된다. 그 칸은 포커스만 잃어도 commit되므로, 표시값과 같으면 수동으로 바꾸지 않는다.
- **대비 보정은 `surface` 확정 이후에 돌려야 한다.** 액센트가 실제로 얹히는 배경은 `surface`가 아니라 `AppTheme`가 흐린 벽지 위에 알파(어두움 0.58 / 밝음 0.78)로 합성한 결과다. 그래서 선형 광량으로 `surfaceY*α + wallY*(1-α)`를 만들어 그걸 기준으로 4.5:1(secondary/tertiary는 그 2/3)을 보장한다. 스크립트 상단 `accent_contrast` 한 값으로 조절.
  - 패널 영역 평균은 감마/선형 **두 번** 측정한다. light/dark 판정 임계값 100이 감마 스케일에 맞춰져 있어 그대로 두고, 합성 계산용으로만 선형 값을 따로 쓴다.
  - 트레이드오프: 저채도 벽지를 4.5까지 올리면 채도가 무너진다(거의 흰색). 색상만 보존 가능하고 더 내줄 게 없다. 3.5로 낮추면 채도가 남는다.
- **창 보더는 `hyprctl eval 'hl.config({...})'`로 런타임에 밀어넣는다** (`applyWindowBorderAccent` in `shell.qml`). `hyprctl keyword`는 Lua 파서에서 동작하지 않는다. 팔레트 갱신 시 + 설정 복원 후에 호출하고, 끌 때는 `hyprctl reload`로 원복.
- 그래서 `look-and-feel.lua`의 `col.active_border`/`inactive_border`는 **폴백일 뿐**이고 `hyprctl getoption` 값이 파일과 다른 게 정상이다 (해당 파일에 주석으로 명시됨).

### 잠금 경로: 쉘 밖의 브로커와 hyprlock 폴백 (2026-10-13)
- **잠금 진입점은 `scripts/session-lock.sh <사유>` 하나다.** IPC `lock engage`(`shell.qml`의 `IpcHandler`)를 `secure`가 나올 때까지 부르고, 안 나오면 hyprlock을 띄운다. SUPER+L(글로벌 + 브로커, 바인드 2개), hypridle(유휴 — 시간은 아래 "자동 잠금" / 절전 전 / `loginctl lock-session`), 덮개(`scripts/lid-closed.sh`)가 모두 이걸 탄다. **쉘 안에서 잠금을 걸 때는 `root.requestLock(reason)`** — 즉시 잠그고 브로커를 `systemd-run`으로 쉘 cgroup 밖에 띄운다. `lockScreen.engage()`를 직접 부르면 쉘이 잠그다 죽었을 때 받아줄 것이 없다.
- **자동 잠금 시간·켜기/끄기 (2026-10-13):** Settings → Lock & Privacy → Auto Lock. 유휴 잠금은 여전히 hypridle 소유이고 쉘은 선택만 기록한다 — `shell.qml`의 `autoLockEnabled`/`autoLockTimeout` → `syncAutoLock()` → `scripts/idle-lock.sh set <초|off>` → `~/.local/state/quickshell/idle-lock`(한 줄). `~/.config/hypr/hypridle.conf`에는 제공하는 값마다 리스너가 하나씩 있고(60/120/180/300/600/900/1800/3600) 각자 `idle-lock.sh fire <자기 초>`를 부른다. 스크립트는 기록된 값과 같은 리스너에서만 브로커(`session-lock.sh idle`)로 `exec`한다. 그래서 설정을 바꿔도 hypridle을 재시작하거나 conf를 다시 쓰지 않는다. **모르는 경우는 전부 300초 잠금으로 떨어진다**(파일 없음·깨짐·해당 값의 리스너 없음) — "잠그지 않음"은 파일이 정확히 `off`일 때뿐이고, 그때도 절전 전 잠금(`before_sleep_cmd`)은 남는다. 값을 추가하려면 세 곳: conf의 리스너, `Settings.qml`의 `autoLockTimeoutOptions`, `shell.qml`의 `validAutoLockTimeout()`. **`idle-lock.sh fire <초>`를 직접 실행하지 말 것** — 현재 설정값과 같으면 실제 세션이 잠긴다. 검증은 `scripts/test_idle_lock.sh`(상태 파일·conf·브로커를 전부 임시 경로로 대체)와 읽기 전용 `idle-lock.sh get`으로 한다. conf 백업: `hypridle.conf.bak-20261013-autolock`.
- **기준은 요청이 아니라 `secure`다.** 절전·화면 끔(`runAfterLock`)은 `lockScreen.brokerState === "secure"`에서만 실행된다. 요청 직후 화면을 끄면 잠금 서피스가 첫 프레임을 못 그려서 Hyprland가 5초 타이머로만 확인해 주고, 그 사이 쉘이 IPC에 응답하지 못해 브로커가 hyprlock으로 넘어간다(실측 2026-10-13).
- **덮개 절전은 logind 소유다** (`/etc/systemd/logind.conf.d/99-quickshell-lid.conf`, `HandleLidSwitch=suspend`). 잠금은 hypridle `inhibit_sleep = 3`이 보장한다 — Hyprland는 락 클라이언트에 `locked`를 보내는 같은 지점에서 lock-notify를 보내므로, 화면이 덮이기 전에는 절전이 풀리지 않는다. 쉘은 `lidCloseAction !== "lock-suspend"`일 때 `handle-lid-switch` inhibitor를 쥐어서 logind를 막고, 죽으면 inhibitor가 풀려 logind 절전으로 떨어진다. 쉘이 스스로 `systemctl suspend`를 부르는 것은 전원 메뉴 Sleep뿐이다.
- **`misc:allow_session_lock_restore = true`는 살아 있는 락도 통지 없이 대체하게 한다** (0.56.2 `SessionLockManager.cpp`). 죽은 락을 이어받으려면 필요하지만, 쉘과 hyprlock의 경합을 컴포지터가 더는 막아주지 않는다. 그래서 브로커가 파일 셋으로 중재한다: `intent`(잠금을 원함 — 요청 전에 쓰고 인증 해제 뒤에만 비움, 새 프로세스가 이걸 보고 `lockFromIntent()`로 다시 잠근다), `fallback`(hyprlock이 떠 있음 — 쉘은 잠그지 않는다), `compositor-*-at`(hypridle이 찍는 컴포지터의 실제 잠금/해제 시각 — 쉘이 "secure"라는데 이것과 어긋나면 그 락은 대체당한 것이고 브로커가 쉘을 죽인다).
- **`FileView`는 삭제된 파일에 대해 예전 내용을 계속 돌려준다** (0.3.2 실측: `rm` 뒤 `reload()` + `text()`가 그대로). 없는 파일은 빈 문자열, 비우거나 다시 쓴 파일은 `reload()` 뒤 정상이다. 쉘이 읽는 상태 파일은 양쪽 모두 `: > file` / `setText("")`로만 비운다.
- **`quickshell ipc call`은 대상이 없어도 종료 코드 0이다** ("Target not found."만 출력). 스크립트는 출력 문자열로 판정할 것.
- **`quickshell.service`는 `KillMode` 기본값(control-group)이다.** 쉘이 멈추거나 죽으면 `Process` 자식과 `execDetached`로 띄운 것까지 전부 죽는다. 쉘보다 오래 살아야 하는 것은 `systemd-run --user --scope`로 띄울 것(`ControlCenterLaunchPage.runInOwnScope()`, `awww-daemon`). 재시작 주체는 systemd 하나다 — Quickshell 자체 크래시 핸들러는 꺼 두었다(`QS_DISABLE_CRASH_HANDLER`). `PamContext`가 쉘을 fork한 자식에서 도는데 그 자식이 핸들러를 상속해서, 부모가 죽은 뒤 크래시하면 쉘을 통째로 하나 더 띄웠다(2026-10-12 중복 인스턴스의 원인).
- 브로커 분기는 `scripts/test_session_lock.sh`로 돌린다(쉘·hyprlock·컴포지터를 스텁으로 대체, 아무것도 잠그지 않는다). 브로커를 고치면 반드시 돌릴 것.
- **패키지 업그레이드 뒤 점검** (`scripts/check-versions.sh`가 `scripts/expected-versions`와 다르면 시작 시 알린다): 잠근 채 QML 저장 → 잠금 화면 유지 + `lock status`가 `secure` / 잠근 채 `pkill -SEGV -x quickshell` → 잠금 화면 복귀 / 쉘을 `kill -STOP` 한 채 덮개 닫기 → hyprlock / `systemctl suspend` → 잠긴 뒤 절전. 전부 사용자가 TTY를 열어 두고 수행한다.

### 잠금화면 (LockScreen.qml)
- **라이브 전환(P3, 2026-10-07)**: `WorkspaceCamera.pluginAvailable` 검출을 공유한다(`DISABLED` 제외). `shortcut` / `power-menu`만 잠금 전에 `quickshell-lock-curtain` 레이어(Overlay, Exclusive 입력)를 매핑하고, 벽지 준비 + 최소 32ms 또는 최대 120ms 뒤 `slide_lock(720 * motionScale)`을 보낸다. `locking` ACK 150ms, `covered` → 이미 덮인 잠금 서피스 생성 → `WlSessionLock.secure`에서 레이어 unmap / `slide_end`. 카드·시계는 다음 tick에 페이드인한다. `LockBackdrop.qml`은 두 커튼의 벽지 / FastBlur(64) / `#40000000`을 공유하며 레이어는 기존 정지 배경까지 포함해 불투명하다.
- 라이브 잠금 실패 / 무응답은 레이어를 내리고 기존 grim 경로로 돌아간다. **1초 `lockEngageSafetyTimer`는 engage 시작 때 켜고 폴백에서 연장하지 않는다.** 슬라이드 도중 lid 요청이 들어와도 바로 grim 경로로 전환한다. `lid` / 절전 / 알 수 없는 사유는 처음부터 기존 경로이며 `lock-suspend` 배선은 그대로다.
- 라이브 해제: 인증 성공 후 기존 500ms beat → 잠긴 상태에서 `slide_unlock(duration)`으로 잠금 이미지를 플러그인 자체 FB에 복사·arm → `armed`에서 `finishUnlock()` → 첫 해제 프레임 p=1부터 컴포지터가 실제 화면을 올린다. 실패 / 150ms 무응답은 기존 `retractAnim`으로 복귀하고, **인증 성공 시 시작하는 1.6초 `unlockTimer`를 유지**한다. 프리뷰는 라이브 API를 사용하지 않는다.
- 플러그인은 잠금 중 데스크톱을 합성하지 않는다. lock 이벤트는 잠금 방향 슬라이드를 종료하며, unlock arm/covered 홀드는 2초에 자동 해제한다. `qsslide` 이벤트는 카메라 이벤트와 별개이며 `Hyprland.rawEvent`의 `event.name` / `event.data`로 읽는다. 새 빌드는 사용자 재로드 전까지 현재 컴포지터에 적용되지 않는다. **검증 중 hyprctl·잠금·파워 UI 디스패치를 실행하지 않는다.**
- 리로드 복구: 이미 held인 잠금은 기존처럼 재인증을 요구하고 커튼을 덮은 채 복구한다. 프리락 중 리로드는 `lockPending`을 복원해 즉시 잠근다. 플러그인 검출이 늦게 도착해도 이전 unlock arm은 `slide_end`로 정리한다. `WlSessionLockSurface.visible` 구독 금지, 해제는 `finishUnlock()`의 `lockPersistence.lockHeld = false` 한 곳뿐이다.
- 폴백/프리뷰 커튼 전환: grim 스냅샷(→ `XDG_RUNTIME_DIR`, 잠금 해제 시 삭제)이 커튼 하단에 지오메트리 바인딩으로 종속. 애니메이션할 Item에 `anchors.fill`을 쓰면 y가 무시된다 — 명시적 width/height 사용.
- 폴백 잠금은 grim 종료 후 `engageLock()`(멱등, 1초 폴백 타이머), 해제는 retract 애니메이션 `onFinished` → `finishUnlock()`(멱등, 1.6초 백스톱 타이머). **월클럭 타이머와 애니메이션을 경주시키지 말 것** — 완료 시그널로 구동한다.
- 인증은 PamContext(서비스 파일은 `/etc/pam.d/quickshell-lock`이 있으면 그것, 없으면 `hyprlock` — `passwordPamConfig()`. 없는 이름을 주면 PAM이 조용히 `other`(거부)로 떨어진다), 응답은 `onPamMessage`에서만 `respond()` (공식 예제 패턴), 8초 PAM 타임아웃 안전장치 있음.
- 잠금 UI는 `LockSurfaceContent.qml`에 있고 컨트롤러 객체(`lock`) 하나만 받는다(계약은 파일 상단 주석). 실제 잠금은 `LockScreen`, 프리뷰는 `LockPreview`(가짜 PAM: `fail` 입력 시 실패, 그 외 성공)가 컨트롤러다.
- 프리뷰 상단 칩(Slow auth / Max tries / Low battery / Charging / Fake track / Slow motion)으로 재현하기 어려운 상태를 띄운다. `motionScale`은 시각 애니메이션에만 곱하고 로직 타이머(idle·PAM 타임아웃)에는 곱하지 않는다.
- 멀티 모니터: 카드는 잠금 시점의 포커스 모니터(`primaryScreenName`)에만 뜬다. **모니터 1개면 `lockSurface.screen`을 읽지 않는다**(단락 평가). 주 모니터 판정이 불확실하면 모든 화면에 카드를 띄운다 — 카드 0개는 잠금 해제 불가다.
- **pam_faillock이 PAM 스택에 있다** (`hyprlock` → login → … → `system-auth`, 기본값 deny 3 / fail_interval 900 / unlock_time 600). 잠긴 동안은 맞는 비밀번호도 실패한다. `LockScreen`은 `faillock --user`와 설정 파일로 `lockoutUntil`을 계산하고, 그 시각까지만 제출을 막는다. **파싱이 불확실하거나 영구 잠금(unlock_time 0)이면 절대 막지 말 것** — 판단은 PAM에 맡긴다. 실패 기록은 인증 성공 시 초기화된다.
- **`quickshell:lock-preview`는 디스패치해도 안전하다** — 세션 잠금·PAM을 전혀 건드리지 않는 일반 오버레이 창이다. 단 키보드가 Exclusive라 열어둔 동안 사용자 키를 먹으므로 다른 팝업처럼 ~1.5초만 열 것. 닫기: 같은 디스패치 / Close 버튼 / welcome에서 Esc.
- 프리뷰 창 안에서 `onFocusChanged`에 `forceActiveFocus()`를 걸면 창 생성 시 `RangeError: Maximum call stack size exceeded`가 난다(실측 2026-10-06). 필요 없다 — `focus: true` 바인딩만으로 창 활성화 시 activeFocus가 잡힌다.

### 워크스페이스 오버뷰 입력 (2026-10-12)
- SUPER+숫자는 컴포지터 바인드가 먼저 소비하므로 오버뷰 서피스의 `Keys`로는 오지 않는다. `keybindings.lua`가 `hl.get_layers()`에서 `quickshell-workspace-camera` 매핑을 확인해 `quickshell:overview-workspace-N` 글로벌로 돌린다. 라이브 레이어 목록을 읽으므로 셸이 죽어도 키가 묶이지 않는다.
- 오버뷰가 열릴 때 `shell.qml`이 `root.ensureEnglishInput()`을 부른다. 한글 조합 중에는 `M`/`A`/숫자 같은 단일 키가 `Keys`로 오지 않는다. 다른 Quickshell 입력과 같은 관례로, 닫을 때 이전 입력기를 복원하지 않는다.
- 가장자리 드웰은 포인터 아래 플레이트가 아니라 `candidateWorkspaceId` 기준으로 한 칸씩 움직인다. 오버뷰 배율에서 화면 가장자리 포인터는 이미 이웃 플레이트 위에 있다.
- 포인터 운반 타깃은 `retargetPointerCarry()` 하나가 계산하고, 카메라가 움직일 때도 다시 계산한다.
- 창 모양 오버레이의 radius는 `windowRounding * 배율`, 플레이트 외곽선은 사각 플레이트 텍스처에 맞춰 radius를 두지 않는다.

### 워크스페이스 오버뷰 창 운반 (2026-10-12)
- 손에 든 물건은 창 모양 카드(`carryGhost`)다. 크기는 `shape × cameraScale × carryHeldFactor`, 위치는 `포인터 − 잡은 비율 × 크기`라서 크기가 바뀌어도 잡은 지점이 커서 아래에 남는다. `shape`은 실제 이동이 계획됐으면 목적지 타일, 아니면 원래 창이다.
- 같은 워크스페이스에서 아무것도 바뀌지 않는 놓기는 `planDrop`이 `"stay"`로 돌려준다. 오버레이는 이동 예고를 숨기고, `commitCarry`는 착륙·소리 없이 운반만 끝낸다. 플로팅 창의 착지 위치도 잡은 비율 기준이다.
- 플러그인 모드에서는 실제 창을 컴포지터가 그리므로 `LiveWindowPreview.opacity`로 원래 창을 흐리게 할 수 없다. 원래 자리 표시(막 + 점선)는 스트립 오버레이와 폴백 오버레이 양쪽에 있다.
- 우클릭 Sticky 운반 중에는 `stickyTracker`(z 750)가 포인터 입력을 전부 받는다. 휠은 루트 `WheelHandler`로 흘러야 하므로 `onWheel`을 달지 않는다.
- `WorkspaceCameraHint`의 프로퍼티 이름이 `overview`인 이유: 카메라 루트 id가 `camera`라 `camera: camera`는 자기 자신에 바인딩된다.
- 오버뷰 토글(SUPER+R)은 열려 있을 때 `candidateWorkspaceId`로 착륙한다. 원래 워크스페이스로 돌아가는 것은 Esc와 포커스 해제뿐이다.
- 빈 워크스페이스의 예측 타일은 모니터 전체가 아니라 `soloTileRect`(모니터 − reserved − `gaps_out` − 테두리)다. 뷰가 활성화될 때만 측정한다.
- 운반 중 좌우 패닝 구역은 화면 폭의 `edgeDwellZoneRatio`다. 이웃 플레이트가 보이는 영역보다 좁게 유지해야 패닝 없이 이웃 타일에 바로 놓을 수 있다.
- 그룹 이동: `markedAddresses`에 표시된 창을 집으면 `carryAddresses`가 표시된 창 전체가 된다(`carryAddress`는 잡은 창 그대로). 세 배열 프로퍼티는 제자리 변경이 바인딩에 통지되지 않으므로 항상 새 배열을 대입한다.
- 그룹 놓기는 `planGroupDrop`/`executeGroupDrop`이 담당한다. 여러 창의 타일 배치는 Hyprland가 정하므로 타일별 예고 없이 개수만 표시하고, 이동은 `hyprctl --batch` 한 번으로 보낸다. `moveWindowProcess`는 단일 창 배치 보정을 돌리므로 재사용하지 않는다.

### 코드 스타일
- 주석은 영어, "코드가 표현 못 하는 제약"만 서술 (변경 이력·자명한 동작 설명 금지). 기존 파일들의 밀도를 따를 것.
- 테마 색상은 shell.qml에서 프로퍼티 바인딩으로 주입받는 관례 (`backgroundColor`, `accentColor` 등).
- 상태 머신은 문자열 프로퍼티 + 명시적 전이 함수 패턴 (LockScreen의 `lockState` 참조).

## 검증 체크리스트 (모든 수정 후)

1. `qmllint <touched files>` — 현재 전 파일 클린 통과 상태를 유지할 것.
   - **PATH의 `qmllint`는 Qt5판(`qmllint 1.0`)이고 문법만 본다.** 오탈자·괄호는 잡지만 없는 프로퍼티(`Item { bogus: 1 }`)는 통과시킨다. 게다가 진단을 stdout이 아니라 **저널로** 보내서, 실패해도 화면엔 아무것도 안 나온다 — **출력이 비었다고 통과가 아니다. 반드시 종료 코드로 판정할 것** (문법 오류 시 255).
   - 의미 검사가 필요하면 `/usr/lib/qt6/bin/qmllint -I . -I /usr/lib/qt6/qml <files>` (Qt 6.11, stderr로 정상 출력). 단 이 코드베이스에선 노이즈가 압도적이다: `Tokens`/`SystemMetrics` 등이 qmldir 없는 `pragma Singleton`이라 **모든 멤버가 "not found"로 뜬다.** 인라인 `component`의 바깥 id 접근도 전부 "Unqualified access"로 잡힌다. 둘 다 정상 패턴이므로 걸러서 볼 것.
   - 결국 실질적인 검증은 2번(리로드 로그)이다.
2. quickshell 로그에서 리로드 성공 + QML 에러 부재 확인. (크래시는 여기서 드러난다 — 리로드 쌍이 안 찍히거나 로그 디렉터리가 바뀐다. PID 대조는 불필요.)
3. 팝업류는 글로벌 디스패치로 실제 열고 닫기까지. 잠금화면은 2번까지만 하고 라이브 테스트는 사용자에게.
4. Hyprland Lua 설정을 건드렸으면 `hyprctl reload` 후 `hyprctl configerrors` 확인.
