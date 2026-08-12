# Quickshell 작업 지시서

이 디렉토리는 Hyprland 위에서 돌아가는 커스텀 데스크톱 셸(Quickshell QML)이다.
작업 전 반드시 이 문서를 숙지할 것. (최종 갱신: 2026-08-12)

## 구조

- `shell.qml` — 루트. 테마 색상/폰트를 각 컴포넌트에 바인딩으로 내려주고, 글로벌 단축키(`GlobalShortcut`)와 컴포넌트를 배선한다.
- `components/` — 개별 UI. 주요 파일:
  - `Tokens.qml` — 디자인 토큰 (간격 `space*`, 지속시간 `dur*`, 이징 `ease*`, 반경 `radius*`, 폰트 크기/두께). **매직 넘버 대신 항상 토큰 사용.**
  - `LockScreen.qml` — 세션 잠금 (ext-session-lock + PAM). ⚠️ 아래 "위험 구역" 참조.
  - `SidePanel.qml`, `WorkspaceManager.qml`, `PowerLaunchpad.qml`, `Settings.qml`, `PowerConfirmation.qml` — 팝업/패널류.
  - `LiveWindowPreview.qml` — 창 미리보기 타일 (드래그 지원). 수정 전 사용처 grep.
- Hyprland 설정: `~/.config/hypr/hyprland.lua` + `~/.config/hypr/configuration/*.lua`. **네이티브 Lua 파서** 사용 (전역 `hl`). 블러 레이어룰은 `window-rules.lua`, 애니메이션은 `look-and-feel.lua`.

## 환경 특이사항 (실측 검증됨 — 재조사 불필요)

- `hyprctl keyword`는 **동작하지 않음** ("keyword can't work with non-legacy parsers"). 런타임 실험은 `hyprctl eval '<lua>'`, 디스패치는 `hl.dsp.*` DSL 경유:
  `hyprctl dispatch "hl.dsp.window.move({ workspace = 3, window = \"address:0x...\" })"`
- Quickshell은 저장 시 라이브 리로드. 로그: `/run/user/1001/quickshell/by-id/*/log.log`.
  저장마다 `Reloading configuration...` → `Configuration Loaded` 쌍과 QML 에러 부재를 확인할 것.
- UI 토글 테스트 (실제 키바인드와 동일 경로, 자유롭게 사용 가능):
  `hyprctl eval 'hl.dispatch(hl.dsp.global("quickshell:workspace-manager"))'`
  (`power-launchpad`, `settings` 등도 동일 패턴. `shell.qml`에서 이름 확인.)
- 포인터 드래그/키 타이핑은 자동화 수단이 없음 — 해당 플로우는 코드 리뷰로 검증하고 사용자 육안 확인으로 넘길 것.
- `hyprctl eval`은 반환값을 출력하지 않음(항상 "ok"). 값을 보려면 `error(tostring(...))`로 감싸면 에러 메시지에 실려 나옴.
- `hl.dsp.window.move`는 `{ workspace = N, follow = false, window = "address:0x..." }` 외에 `{ direction = "l|r|u|d", window = ... }`도 지원 (실측 2026-08-12):
  방향 이동은 이웃 타일을 분할하며 재삽입되고 **창의 현재 행/열 쪽을 보존**, 같은 노드 안(형제 방향)으로는 **자리 교환**. 명시적 주소로 백그라운드 워크스페이스의 창도 포커스/워크스페이스 전환 없이 조작 가능.
- `movetoworkspacesilent`(= `window.move({workspace=...})`)는 드롭 지점과 무관하게 대상 워크스페이스의 최근 활성 창 옆에 삽입 (절반 선택은 Hyprland 마우스 휴리스틱). WorkspaceManager의 드롭 위치 보정 루프(`runInsertCorrection`)가 이 간극을 메움.

## 위험 구역 — 절대 규칙

1. **세션 잠금을 프로그램적으로 트리거하지 말 것** (`lock-screen` 디스패치 등). 사용자의 실제 세션이 잠긴다. 잠금 라이브 테스트는 항상 사용자 몫.
2. `WlSessionLockSurface.visible`을 읽거나 구독(바인딩/Connections/폴링)하면 **quickshell 자체가 세그폴트** (coredumpctl로 확인됨). `Image.status` 등 다른 프로퍼티 구독은 안전.
3. 잠금 해제는 `sessionLock.locked = false`만 사용. `.unlock()` 호출은 런타임 "not a function" 에러.
4. `LockScreen.qml`의 루트는 `Scope`이며 `WlSessionLock`의 직계 자식 id는 `WlSessionLockSurface` 내부에서 접근 불가 — 구조를 재편하지 말 것 (파일 상단 주석 참조).

## 확립된 컨벤션

### 팝업 퇴장 = 컴포지터 주도 (2026-08-12 확정)
- 팝업은 닫힐 때 즉시 unmap (`visible: open`). 페이드아웃은 Hyprland가 블러와 함께 처리:
  xdg 팝업(PopupWindow)은 `fadePopupsOut`(180ms, almostLinear, In은 의도적으로 비활성 — QML 입장 페이드와 중복 방지), 레이어 서피스(PanelWindow)는 기존 `layersOut`(150ms).
- **QML 퇴장 페이드(`closing` 플래그 + closeTimer로 서피스 유지) 패턴을 재도입하지 말 것.** 블러가 이진 알파 마스크(ignore_alpha)라 페이드 끝에 뿅 사라지는 문제 때문에 제거했다.
- 단 `PowerLaunchpad`/`PowerConfirmation`의 `closing`류 타이머는 시각용이 아니라 확인 다이얼로그 핸드오프용 — 남아 있는 게 정상.
- 예외: `SidePanel.qml`은 슬라이드 퇴장 + `BackgroundEffect.blurRegion`(panel 지오메트리에 바인딩)로 블러가 함께 움직임. 이 방식 유지.

### 블러
- 레이어룰 `blur-quickshell` (`window-rules.lua`): namespace `^quickshell$`, `blur_popups = true`, `ignore_alpha = 0.01`.
- Hyprland 블러는 픽셀 단위 **이진** 마스크 — 강도를 서서히 줄이는 API 없음. 클라이언트 측 페이드 중에는 블러가 풀 강도 유지됨을 전제로 안무를 설계할 것.

### 잠금화면 (LockScreen.qml)
- 커튼 전환: grim 스냅샷(→ `XDG_RUNTIME_DIR`, 잠금 해제 시 삭제)이 커튼 하단에 지오메트리 바인딩으로 종속. 애니메이션할 Item에 `anchors.fill`을 쓰면 y가 무시된다 — 명시적 width/height 사용.
- 잠금은 grim 종료 후 `engageLock()`(멱등, 1초 폴백 타이머), 해제는 retract 애니메이션 `onFinished` → `finishUnlock()`(멱등, 1.6초 백스톱 타이머). **월클럭 타이머와 애니메이션을 경주시키지 말 것** — 완료 시그널로 구동한다.
- 인증은 PamContext(config "hyprlock"), 응답은 `onPamMessage`에서만 `respond()` (공식 예제 패턴), 8초 PAM 타임아웃 안전장치 있음.

### 코드 스타일
- 주석은 영어, "코드가 표현 못 하는 제약"만 서술 (변경 이력·자명한 동작 설명 금지). 기존 파일들의 밀도를 따를 것.
- 테마 색상은 shell.qml에서 프로퍼티 바인딩으로 주입받는 관례 (`backgroundColor`, `accentColor` 등).
- 상태 머신은 문자열 프로퍼티 + 명시적 전이 함수 패턴 (LockScreen의 `lockState` 참조).

## 검증 체크리스트 (모든 수정 후)

1. `qmllint <touched files>` — 현재 전 파일 클린 통과 상태를 유지할 것.
2. quickshell 로그에서 리로드 성공 + QML 에러 부재 확인.
3. `pgrep -x quickshell` — PID가 바뀌면 크래시된 것.
4. 팝업류는 글로벌 디스패치로 실제 열고 닫기까지. 잠금화면은 3번까지만 하고 라이브 테스트는 사용자에게.
5. Hyprland Lua 설정을 건드렸으면 `hyprctl reload` 후 `hyprctl configerrors` 확인.
