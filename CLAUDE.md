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
  - `Settings.qml` — 팝업/패널류.
  - `LiveWindowPreview.qml` — 창 미리보기 타일 (드래그 지원). 수정 전 사용처 grep.
- `splash/shell.qml` — 로그인 스플래시. 본 셸과 **별개의 Quickshell 설정**이라 `components/`를 import하지 않는다(빨리 떠야 함). `~/.config/hypr/configuration/autostart.lua`의 `hyprland.start`에서만 실행되고, 본 셸의 `releaseSplash()`(시작 시 배경화면 적용 직후)가 `quickshell ipc -p <shellDir>/splash call splash finish`로 내린다. 신호가 없어도 `maxCoverTime` 뒤 스스로 종료. `backdropColor`는 Hyprland `misc.background_color`와 같아야 하고, 네임스페이스 `quickshell-splash`에는 `window-rules.lua`의 `no_anim` 규칙이 걸려 있다. 미리보기: Settings → System → Startup → Preview (`previewSplash()`).
- Hyprland 설정: `~/.config/hypr/hyprland.lua` + `~/.config/hypr/configuration/*.lua`. **네이티브 Lua 파서** 사용 (전역 `hl`). 블러 레이어룰은 `window-rules.lua`, 애니메이션은 `look-and-feel.lua`.

## 환경 특이사항 (실측 검증됨 — 재조사 불필요)

- `hyprctl keyword`는 **동작하지 않음** ("keyword can't work with non-legacy parsers"). 런타임 실험은 `hyprctl eval '<lua>'`, 디스패치는 `hl.dsp.*` DSL 경유:
  `hyprctl dispatch "hl.dsp.window.move({ workspace = 3, window = \"address:0x...\" })"`
- Quickshell은 저장 시 라이브 리로드. 로그: `/run/user/1001/quickshell/by-id/*/log.log`.
  저장마다 `Reloading configuration...` → `Configuration Loaded` 쌍과 QML 에러 부재를 확인할 것.
- UI 토글 테스트 (실제 키바인드와 동일 경로):
  `hyprctl eval 'hl.dispatch(hl.dsp.global("quickshell:workspace-manager"))'`
  (`settings`, `control-center` 등도 동일 패턴. `shell.qml`에서 이름 확인.)
  팝업이 열려 있는 동안은 `HyprlandFocusGrab`이 키보드를 독점해 **사용자가 자기 터미널에 치는 키까지 팝업이 먹는다.** 한 번에 ~1.5초만 열고 즉시 닫을 것 — 수 초짜리 캡처 루프 금지.
  ⚠️ **`power-launchpad`는 이 목록에서 제외** — 아래 "위험 구역" 5번 참조.
- 포인터 드래그/키 타이핑은 자동화 수단이 없음 — 해당 플로우는 코드 리뷰로 검증하고 사용자 육안 확인으로 넘길 것.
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
7. **`quickshell ipc call lock engage`, `scripts/session-lock.sh <사유>`, `scripts/lid-closed.sh`, `loginctl lock-session`을 실행하지 말 것** (2026-10-13) — 전부 실제로 세션을 잠근다. 읽기 전용인 것은 `quickshell ipc call lock status`와 `session-lock.sh recover`(잠금 의도가 없으면 즉시 종료)뿐이다. **QML을 저장하기 전에 `quickshell ipc call lock status`가 `unlocked`인지 확인할 것** — 로그를 뒤지는 것보다 확실하다.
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

### 블러
- 레이어룰 `blur-quickshell` (`window-rules.lua`): namespace `^quickshell$`, `blur_popups = true`, `ignore_alpha = 0.01`.
- Hyprland 블러는 픽셀 단위 **이진** 마스크 — 강도를 서서히 줄이는 API 없음. 클라이언트 측 페이드 중에는 블러가 풀 강도 유지됨을 전제로 안무를 설계할 것.

### 컨트롤 센터 본문 (2026-09-09)
- 3열 구조이고 폭은 고정 px가 아니라 `leftColumnFraction`/`rightColumnFraction` 비율이다. 세로는 **가장 긴 중앙 컬럼**(SYSTEM 라벨 + 게이지 2개 + DISK/NET 그래프 2줄 + 미디어 패널)에 맞춰 `Tokens.controlCenterHeight`를 정한다.
- **세 컬럼 모두 `Column`이 아니라 `Item` + (상단 `Column` / 하단 앵커 요소)** 구조다 — 위에서만 쌓으면 남는 높이가 바닥에 큰 구멍으로 몰린다. 좌측은 날씨+세션+퀵액션 그룹, 중앙은 미디어 패널, 우측은 슬라이더 카드를 `anchors.bottom`으로 고정해 세 컬럼이 같은 밑변을 공유한다. 하드 스택은 좌측뿐이고, 중앙·우측은 각자 마지막 카드가 늘어나며 남는 높이를 흡수한다.
- **날씨 카드는 캘린더 아래가 아니라 하단 그룹에 있다.** 캘린더는 달에 따라 5주/6주로 바뀌어서, 그 아래 놓인 것은 무엇이든 달이 넘어갈 때마다 `calendarRowHeight`만큼 위아래로 움직인다.
- **미디어 패널(`MediaLpPanel`)은 남는 높이를 받아도 안전하다** — 내부가 위에서부터 쌓이는 구조가 아니라 뷰포트 상/하단에 각각 앵커돼 있어서, 높이가 늘면 가운데 LP 밴드가 덜 잘릴 뿐이다. `viewportHeight: 128`은 하한값.
- `SystemMetrics.active`는 컨트롤 센터가 열려 있을 때만 true다. **그래프용 히스토리(`diskHistory`/`netHistory`)만은 예외로 항상 수집한다** — 열 때마다 빈 축에서 48초를 기다리게 할 수는 없다. 순간값 readout을 추가할 때는 `active` 게이트를 따르고, 히스토리성 데이터만 상시 타이머에 얹을 것.
- 텍스트 위계는 **3단**이다: `textColor`(값) > `mutedTextColor`(라벨·상태) > `faintTextColor`(맥락 — uptime, 데스크톱 이름, 지역명, 그래프의 보조 수치, 배터리 잔여시간). 2단만 쓰면 값과 그 값을 수식하는 정보가 같은 무게로 읽혀 모든 카드가 동등하게 중요해 보인다.
- 오버레이 상호배제는 `shell.qml`의 `closeOverlaysExcept(keep)` 하나로 처리한다. GlobalShortcut과 컨트롤 센터 퀵 액션이 같은 함수를 쓴다 — 복사본을 두면 오버레이가 추가될 때 갈라진다. **`keep === "power"`는 컨트롤 센터도 닫지 않는다** — 전원 메뉴와 컨트롤 센터는 같은 바의 두 상태라 `CenterBar.setPowerMenuOpen()`이 한 번의 리사이즈로 직접 넘겨받는다.
- 퀵 액션에 Wi-Fi/Bluetooth를 넣지 말 것 — 우측 컬럼에 이미 토글 행이 있고, 같은 상태에 컨트롤이 둘이면 패널이 자기모순을 일으킨다. 현재 4칸은 **DND / 야간 조명 / 잠금 / 전원**이다. 앞 둘은 모드, 뒤 둘은 일회성 액션.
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
- 이식된 페이지들은 `panel`이 아니라 **`host`** 프로퍼티로 색상/함수를 받는다(예전 사이드패널 PopupWindow 대신 `ControlCenter` Item이 온다는 뜻). `ControlCenter.qml`이 `panelCardColor` 등 예전 이름 그대로의 별칭 프로퍼티와 `clamp01`/`nodeTitle`/`setNodeVolume`/`toggleNodeMute`/`closeLaunchPage`/`closeConnectivityManager`를 제공해서 이식된 파일들은 거의 손대지 않았다.
- **`activeTab`/`connectivityMode`는 `CenterBar`가 소유하고, `ControlCenter`는 읽기 + `tabRequested(tab, mode)` 시그널로 변경을 요청만 한다.** `ControlCenter.qml` 안에서 `controlCenter.activeTab = ...`처럼 직접 대입하면 `CenterBar`가 걸어둔 바인딩이 끊긴다 — 반드시 시그널을 emit할 것.
- Wi-Fi/Bluetooth는 여전히 같은 "connectivity" 탭의 두 모드이고, 탭 바에는 별도 아이콘 두 개로 노출된다. 선택 표시는 `activeTab === "connectivity" && connectivityMode === "wifi"/"bluetooth"`를 **둘 다** 비교해야 한다(하나만 보면 두 탭이 같이 켜진다).
- 두 스캔 폴(`ConnectivityService.scanning`, `BluetoothService.scanning`)은 `Binding`으로 `controlCenter.active && activeTab === "connectivity"` + 모드에 묶는다 — 블루투스 쪽은 3초마다 busctl tree + 디바이스당 프로퍼티 4개다.
- **컨트롤 센터를 닫으면 `activeTab`이 무조건 "overview"로 리셋된다** (`CenterBar.setControlCenterOpen(false)`에서). 마지막으로 보던 탭을 복원하지 않는다 — "한눈에 보기"가 목적인 패널이라 매번 대시보드로 여는 게 낫다는 판단. 탭 선택은 더 이상 `settings.json`에 저장되지 않는다(`sidePanelSelectedLaunchPage`/`sidePanelConnectivityMode` 제거됨. `sidePanelWallpaperDir`/`sidePanelWallpaperViewMode`는 이름만 같을 뿐 Settings 벽지 탭 소유라 그대로 남아있다).
- 알림 벨(collapsed 헤더)과 `SUPER+A`(`quickshell:notifications` 디스패치, 예전 `quickshell:side-panel`)는 둘 다 `centerBar.openControlCenterTab("notifications", "")`로 수렴한다 — 이미 다른 탭으로 열려 있으면 닫았다 여는 대신 탭만 전환한다.

### Launch 탭 모드 / 클립보드 (2026-10-08)
- **클립보드 히스토리는 별도 팝업이 아니라 Launch 탭의 세 번째 모드다** (Apps / Files / Clipboard). `ClipboardHistory.qml`은 삭제되었다. `SUPER+V`(`quickshell:clipboard-history`)와 Overview의 Clipboard 퀵 액션은 둘 다 `("launch", "clipboard")`로 수렴한다.
- **`launchMode`도 `connectivityMode`와 같은 소유 규칙이다**: `CenterBar`가 소유하고 `ControlCenterLaunchPage`는 `host.launchMode`를 읽기만 하며 `host.tabRequested("launch", mode)`로 변경을 요청한다. 빈 mode는 `launcherDefaultTab`(Apps/Files)으로 해석된다.
- 토글 판정은 "클립보드냐 아니냐"만 본다 — `SUPER+O`는 Apps/Files에서 닫고 Clipboard에서는 Apps로 전환, `SUPER+V`는 그 반대.
- **`ListView`의 `model`과 `delegate`를 모드에 따라 같이 바꾸면 순서가 보장되지 않는다.** 전환 순간 클립보드 델리게이트가 앱 객체를 받는다(실측: `Unable to assign [undefined]` 경고 24줄). 델리게이트는 `modelData`의 필드를 직접 바인딩하지 말고 강제 변환한 자체 프로퍼티(`isImage`/`previewText`/`metaText`)를 거칠 것.
- 클립보드 내용은 신뢰할 수 없는 입력이다 — 표시하는 `Text`는 전부 `textFormat: Text.PlainText`.
- 상단바 레이어의 키보드 포커스는 `focusable`이 아니라 `WlrLayershell.keyboardFocus` 3단(None / OnDemand / **Launch 탭과 전원 메뉴만 Exclusive**)이다. OnDemand는 클릭·호버 때만 키보드를 넘겨서, 단축키로 연 탭은 키를 못 받는다. 실제 포커스 확인은 `Window.active`로 — `activeFocus`는 포커스가 없어도 true다.

### 전원 메뉴 = 바 변형 (2026-10-13)
- **`PowerLaunchpad.qml` / `PowerConfirmation.qml`은 삭제되었다.** 전원 메뉴는 `CenterBar`가 372×84 스트립으로 변형되는 상태(`powerMenuOpen`)이고 내용은 `PowerStrip.qml`이다. 다섯 동작은 60px 정사각 타일이다(inset = gap = 12, 반경은 바 반경 − inset으로 동심; 76px → 68px는 사용자가 차례로 과하다고 봤다, 2026-10-13). 확인(Logout/Reboot/Shutdown)도 같은 스트립 안에서 뷰만 바뀐다. 글로벌 이름 `power-launchpad`와 `shell.qml`의 `togglePowerLaunchpad()`는 Hyprland 바인드 때문에 이름을 그대로 뒀다.
- 크기 우선순위는 **지문 프롬프트 > 전원 메뉴 > 컨트롤 센터 > 접힌 바**다. 지문 요청이 오면 메뉴를 닫고(`closeForFingerprintRequest`), 메뉴가 열려 있는 동안 프롬프트는 `blocked`다.
- **`powerMenuEntering`은 `expanding`과 같은 이유로 `powerMenuOpen`보다 먼저 대입한다** (Behavior는 시작 시점에 duration을 읽는다). 컨트롤 센터에서 넘어올 때는 `powerMenuOpen`을 먼저 켠 뒤 컨트롤 센터를 닫아야 폭/높이가 접힌 크기를 거치지 않는다.
- 스트립이 키보드를 Exclusive로 쥐므로 바깥 클릭으로 닫히게 `center` 창 안에 `HyprlandFocusGrab`이 있다. 루트가 아니라 `center` 안에 둔 것은 위험 구역 6번(루트 형제 순번) 때문이다.
- **이미 매핑된 레이어에서 `keyboardFocus`를 Exclusive로 바꾸는 것과 같은 턴에 `HyprlandFocusGrab`을 켜면 Hyprland가 그랩을 즉시 해제한다** (실측 2026-10-13, 버리는 설정으로 측정: 동시 활성화 → 3ms 뒤 `cleared`, 1ms만 늦춰도 유지). `onCleared`가 메뉴를 닫으므로 증상은 "단축키를 눌러도 반응 없음"이다. 그래서 그랩은 `powerMenuOpen`이 아니라 `powerGrabArmed`에 묶여 있고, 이 값은 `centerBar.Window.active`가 참이 된 뒤 50ms 타이머가 켠다. 열 때 매핑되는 창(Settings 등)은 해당 없음.
- **타일 넓어짐 (2026-10-13):** hover되거나 키보드로 선택된 타일은 60 → 120px로 넓어지며 아이콘 옆에 이름이 나오고, 스트립 폭도 타일당 60px 늘어난다(372 / 432 / 492). 확인 화면은 항상 432px(넓어진 타일 하나 분)이라 타일 ↔ 확인 전환에서 바가 움직이지 않는다. 타일은 `reveal`(0..1) 하나로 폭·아이콘 위치·이름 투명도를 몰고, 바는 자기 `Behavior on width`로 `stripWidth` 목표값을 따라간다 — **두 애니메이션의 duration/easing이 같아야**(`durBarCollapse`/`easeStandard`) 타일 줄과 바가 프레임마다 맞는다. 그래서 `expandedCount`는 바인딩이 아니라 `syncExpansion()`이 대입하고, 그 직전에 `resizeRequested()`를 보내 `CenterBar`가 `expanding = false`로 내리게 한다(열릴 때 쓴 overshoot 곡선을 물려받지 않도록). `expandedCount`를 바인딩으로 바꾸거나 타일 쪽 곡선만 바꾸지 말 것. `hoveredIndex`는 타일에 들어갈 때만 대입되고 루트 `HoverHandler`가 "포인터가 바를 떠남"일 때만 지운다 — 타일 사이 틈에서 지우면 바가 줄면서 다른 타일이 포인터 밑으로 밀려와 진동한다. hover는 여전히 `selectedIndex`를 건드리지 않는다.
- 안전 규칙(되돌리지 말 것): 열릴 때 `selectedIndex = -1`, hover는 시각 강조만, 확인 화면은 Enter만 실행(Space·숫자는 삼킨다). 숫자 1~5 즉시 실행은 의도된 빠른 경로다.

### settings.json 저장 (2026-10-08)
- **`savePreferences()`에 키를 추가하는 것만으로는 저장되지 않는다.** 루트에 `on<Prop>Changed: queueSavePreferences()`가 있어야 그 값의 변경이 저장을 예약한다. 없으면 다른 설정이 우연히 저장될 때만 디스크에 반영된다 — 야간모드를 꺼도 리로드마다 다시 켜지던 원인이 이것이었다(`nightLightEnabled`, `doNotDisturb`, `playerTargetMode`, `recentWallpapers`, `wallpaperCollections` 다섯 개가 빠져 있었다).

### 컨트롤 센터 캘린더 (2026-09-09)
- `date`(살아있는 시계)와 `monthOffset`(사용자가 넘긴 위치)은 분리한다. "오늘" 표시는 **`showingToday`(offset 0)일 때만** 그린다 — 안 그러면 내년 3월 9일에도 마커가 붙는다.
- 월 이동은 `new Date(year, month + offset, 1)`로 정규화한다. 12/-1 롤오버를 손으로 계산하면 연도 off-by-one이 난다.
- 컨트롤 센터가 열릴 때마다 `returnToToday()`를 호출한다(`ControlCenter.active` ← `CenterBar.controlCenterOpen`). 3일 전에 넘겨둔 달이 그대로 뜨는 건 기능이 아니라 버그다.
- 월 라벨 자체가 "오늘로 복귀" 버튼이다. 별도 컨트롤을 안 만들려는 것이고, offset 0일 때는 비활성(눌러도 할 일이 없는 버튼을 두지 않는다).

### 야간 조명 / DND (2026-09-09)
- 야간 조명은 **`decoration:screen_shader`**(`assets/shaders/night-light.frag`)로 구현. hyprsunset/wlsunset/gammastep 중 설치된 게 없고, 데몬 없는 토글은 없느니만 못하다. 켜기/끄기 모두 `hyprctl eval 'hl.config({ decoration = { screen_shader = "..." } })'` (빈 문자열이 끄기). 이 옵션은 이 서비스가 독점 소유한다 — 끌 때 이전 값을 복원하지 않는다.
- **화면에 이미 그려진 픽셀을 바꾸는 런타임 컴포지터 옵션은 전부 `CompositorConfig.apply("hl.config({...})")`를 거친다.** 직접 `hyprctl eval`을 부르지 말 것. Hyprland는 손상(damage)된 영역만 다시 그리는데 Lua API로 옵션을 바꾸는 것은 아무것도 손상시키지 않아서, 새 값이 "마침 다시 그려지는" 영역에만 적용되고 나머지는 옛 픽셀을 유지한다 — 야간모드를 켠 직후 화면이 찢어져 보이다가 마우스를 움직이면 정상이 되는 증상이 이것이다. 블러도 같다.
- **`hl.dsp.force_renderer_reload()`만으로는 부족하다** (실제로 시도했고 증상이 줄기만 했다). 이건 다음 tick에 모니터 리로드를 예약하는데 `hl.config`도 마찬가지라, 옵션이 아직 안 들어간 프레임에서 전체 손상이 소비되면 그 재렌더는 헛수고가 된다. `CompositorConfig`는 대신 **`debug:damage_tracking`을 0으로 내렸다가 250ms 뒤 2로 복구**한다 — 그 구간의 모든 프레임이 출력 전체를 다시 그린다. `force_renderer_reload()`는 *유휴 화면에서 프레임 자체가 스케줄되게* 하는 용도로 같이 남겨둔다.
- 복구값 2는 **읽어오지 않고 상수로 박는다.** 라이브 값이 0인 경우는 이전 셸이 그 구간 안에서 죽었을 때뿐이고, 그걸 읽어 저장하면 고장난 상태가 영구히 고착된다. `~/.config/hypr` 어디에도 이 옵션을 설정하지 않는다.
- **동작만 바꾸는 옵션(`cursor:no_warps`)은 여기를 거치지 말 것.**
- **스크린 셰이더는 `uniform float time`을 받는다** — 셰이더 로드 시점에 0에서 시작하는 실제 초 단위다(2초짜리 램프를 4회 샘플링해 실측). Hyprland는 스크린 셰이더에 커스텀 uniform을 넘길 방법이 없으므로, 야간모드 페이드는 **어느 파일이 로드되었는지가 곧 방향**이다: `night-light-in.frag`(중립→따뜻) / `night-light-out.frag`(따뜻→중립) / `night-light.frag`(정적, `time` 없음).
- **damage tracking만 끄는 것으로는 애니메이션이 보이지 않는다. `debug:vfr`도 같이 꺼야 한다.** damage tracking은 *한 프레임에서 얼마나* 다시 그릴지를 정하고, VFR은 *프레임이 있기는 한지*를 정한다. VFR이 켜져 있으면 유휴 데스크톱은 프레임을 거의 내보내지 않아서, 0.6초 페이드가 한두 단계로 건너뛰고 결국 스냅으로 보인다. (`misc:vfr`이 아니라 **`debug:vfr`**이다 — 0.56에서 `misc.vfr`은 unknown config key.)
- **이 두 증상(찢어짐·스냅)은 스크린샷으로 검증할 수 없다.** wlr-screencopy가 캡처 시점에 모니터를 새로 렌더링하므로, 실제로 무엇이 화면에 표시됐든 grim은 항상 올바른 순간 프레임을 본다. 화면을 직접 봐야 판단할 수 있다.
- **`time`을 읽는 셰이더는 damage tracking이 0인 동안에만 로드되어 있어야 한다.** damage tracking이 켜진 채로 두면 더 이상 손상되지 않는 영역이 마지막으로 그려진 `time`에 얼어붙는다 — 상단 스트립이 t≈0(=완전 검정)에 고정되는 것을 실측했다. 그래서 `NightLightService`는 페이드가 끝나면 정적 셰이더로 교체하거나 비운다. 순서 검증됨: in.frag(hold 700ms) → 432ms 뒤 night-light.frag → damage_tracking 2 복구.
- **`CompositorConfig.apply(expr, holdMs)`의 두 번째 인자**로 애니메이션되는 변경은 더 긴 damage 창을 요구할 수 있다. 창은 재시작 타이머가 아니라 **마감시각(`holdUntil`)**으로 관리한다 — 짧은 호출이 긴 호출의 창을 잘라먹지 않도록.
- **`mapToGlobal`은 컨트롤 센터가 닫혀 있을 때 엉뚱한 좌표를 준다.** 본문은 접힌 상태에서도 최종 크기로 레이아웃되고 뷰포트 clip으로만 가려지므로, 좌표를 재려면 반드시 패널이 열린 뒤에 찍을 것(실측: 닫힘 1120,206 / 열림 1114,250).
- **`clip: true`는 둥근 모서리가 아니라 바운딩 사각형으로 자른다.** 슬라이더 채움이 10% 이하일 때 Qt가 모서리 반경을 자기 높이의 절반으로 클램프해 트랙보다 각진 모서리가 되고, 그게 알약 윤곽 밖으로 삐져나왔다. 트랙에 `layer.enabled` + `OpacityMask`(마스크는 형제 Rectangle, 마스킹 대상 레이어의 자식이면 안 됨)를 걸어야 실제로 막힌다.
- **스크린 셰이더는 GLES 3.00으로 써야 한다.** Hyprland 0.56이 동봉한 프래그먼트 셰이더는 예외 없이 `#version 300 es`이고(`/usr/include/hyprland/src/render/shaders/`), 이게 `tex300.vert`/`tex320.vert`와 링크된다. 옛날 `varying`/`texture2D`/`gl_FragColor` 형식은 `#version`이 없어서 100으로 떨어지고 **`Screen shader parser: Error linking program: all shaders must use the same shading language version`**로 링크 자체가 실패한다. 기준 원본은 같은 디렉터리의 `passthru.frag` — `in vec2 v_texcoord;` + `layout(location = 0) out vec4 fragColor;` + `texture()`. `#version`은 파일 첫 줄에 둘 것.
- **이 오류는 Hyprland 로그에 안 남는다.** 화면 알림으로만 뜬다(`hyprland.log`는 셰이더 적용 중에도 한 바이트도 안 늘어난다). 검증은 `grim -t ppm`으로 작은 영역을 찍어 채널 평균을 비교하는 게 확실하다 — 정상 적용 시 R 그대로 / G ×0.82 / B ×0.58 (실측 29.51→29.51, 35.79→29.18, 47.53→27.30).
- 컴포지터는 셸이 죽어도 셰이더를 유지하므로, `shell.qml`은 부팅 시 **false여도 무조건** `NightLightService.apply()`를 호출한다.
- DND는 토스트만 막고 알림 자체는 계속 수신·기록한다(사이드패널 목록에 남는다). 상단바 `NotificationButton`이 `bell-off`로 바뀌는 게 패널을 다 닫았을 때 유일한 표시다.

### 다이내믹 액센트 (2026-09-09)
- 샘플링은 `gaia-extract-accent.sh`. 톤 연산은 전부 **CIE L\* + 선형 광량**에서 한다 — 감마 채널을 그대로 스케일하면 색상(hue)이 끌려간다.
- **대비 보정은 `surface` 확정 이후에 돌려야 한다.** 액센트가 실제로 얹히는 배경은 `surface`가 아니라 `AppTheme`가 흐린 벽지 위에 알파(어두움 0.58 / 밝음 0.78)로 합성한 결과다. 그래서 선형 광량으로 `surfaceY*α + wallY*(1-α)`를 만들어 그걸 기준으로 4.5:1(secondary/tertiary는 그 2/3)을 보장한다. 스크립트 상단 `accent_contrast` 한 값으로 조절.
  - 벽지 평균은 감마/선형 **두 번** 측정한다. light/dark 판정 임계값 100이 감마 스케일에 맞춰져 있어 그대로 두고, 합성 계산용으로만 선형 값을 따로 쓴다.
  - 트레이드오프: 저채도 벽지를 4.5까지 올리면 채도가 무너진다(거의 흰색). 색상만 보존 가능하고 더 내줄 게 없다. 3.5로 낮추면 채도가 남는다.
- **창 보더는 `hyprctl eval 'hl.config({...})'`로 런타임에 밀어넣는다** (`applyWindowBorderAccent` in `shell.qml`). `hyprctl keyword`는 Lua 파서에서 동작하지 않는다. 팔레트 갱신 시 + 설정 복원 후에 호출하고, 끌 때는 `hyprctl reload`로 원복.
- 그래서 `look-and-feel.lua`의 `col.active_border`/`inactive_border`는 **폴백일 뿐**이고 `hyprctl getoption` 값이 파일과 다른 게 정상이다 (해당 파일에 주석으로 명시됨).

### 잠금 경로: 쉘 밖의 브로커와 hyprlock 폴백 (2026-10-13)
- **잠금 진입점은 `scripts/session-lock.sh <사유>` 하나다.** IPC `lock engage`(`shell.qml`의 `IpcHandler`)를 `secure`가 나올 때까지 부르고, 안 나오면 hyprlock을 띄운다. SUPER+L(글로벌 + 브로커, 바인드 2개), hypridle(유휴 — 시간은 아래 "자동 잠금" / 절전 전 / `loginctl lock-session`), 덮개(`scripts/lid-closed.sh`)가 모두 이걸 탄다. **쉘 안에서 잠금을 걸 때는 `root.requestLock(reason)`** — 즉시 잠그고 브로커를 `systemd-run`으로 쉘 cgroup 밖에 띄운다. `lockScreen.engage()`를 직접 부르면 쉘이 잠그다 죽었을 때 받아줄 것이 없다.
- **자동 잠금 시간·켜기/끄기 (2026-10-13):** Settings → System → Auto Lock. 유휴 잠금은 여전히 hypridle 소유이고 쉘은 선택만 기록한다 — `shell.qml`의 `autoLockEnabled`/`autoLockTimeout` → `syncAutoLock()` → `scripts/idle-lock.sh set <초|off>` → `~/.local/state/quickshell/idle-lock`(한 줄). `~/.config/hypr/hypridle.conf`에는 제공하는 값마다 리스너가 하나씩 있고(60/120/180/300/600/900/1800/3600) 각자 `idle-lock.sh fire <자기 초>`를 부른다. 스크립트는 기록된 값과 같은 리스너에서만 브로커(`session-lock.sh idle`)로 `exec`한다. 그래서 설정을 바꿔도 hypridle을 재시작하거나 conf를 다시 쓰지 않는다. **모르는 경우는 전부 300초 잠금으로 떨어진다**(파일 없음·깨짐·해당 값의 리스너 없음) — "잠그지 않음"은 파일이 정확히 `off`일 때뿐이고, 그때도 절전 전 잠금(`before_sleep_cmd`)은 남는다. 값을 추가하려면 세 곳: conf의 리스너, `Settings.qml`의 `autoLockTimeoutOptions`, `shell.qml`의 `validAutoLockTimeout()`. **`idle-lock.sh fire <초>`를 직접 실행하지 말 것** — 현재 설정값과 같으면 실제 세션이 잠긴다. 검증은 `scripts/test_idle_lock.sh`(상태 파일·conf·브로커를 전부 임시 경로로 대체)와 읽기 전용 `idle-lock.sh get`으로 한다. conf 백업: `hypridle.conf.bak-20261013-autolock`.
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
