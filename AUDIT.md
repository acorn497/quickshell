# Quickshell 데일리 드라이버 감사 보고서

- 감사일: 2026-10-13
- 대상: `~/.config/quickshell` (브랜치 `workspace-camera`, 커밋 `f729078` + 미커밋 변경 37건)
- 환경: Quickshell 0.3.2 (Arch 패키지), Qt 6.12, Hyprland 0.56.2, 모니터 eDP-1 1920x1080 한 대
- 규모: QML 약 32,000줄 (`shell.qml` 2,073줄 + `components/`)
- 방식: 읽기 전용. 설정 파일은 수정하지 않았다.

근거 표기는 다음과 같다.

| 표기 | 뜻 |
|---|---|
| [로그] | 쉘 로그·journal·코어덤프 기록으로 확인 |
| [측정] | 이번 감사에서 직접 측정 |
| [코드] | 코드만 읽고 확인. 실제 동작은 실행해 봐야 안다 |
| [문서] | quickshell.org v0.3.2 문서로 확인 |
| [추정] | 확인하지 못한 판단 |
| [실행 필요] | 수동 테스트로만 판정 가능 |

## 1. 한 줄 판정

**조건부 가능.** 평소 기능은 갖춰져 있지만, 쉘이 한 번 죽은 뒤의 잠금 경로와 덮개·유휴 처리가 쉘 하나에만 걸려 있어 이 부분을 고치기 전에는 노트북 주력으로 쓰기 어렵다.

## 2. 항목별 상태

| # | 항목 | 상태 | 근거 |
|---|---|---|---|
| 1 | 상태/UI 분리 | 통과 | 싱글톤 18개가 데이터를 소유하고, 설정은 `shell.qml`이 단독으로 저장한다. |
| 2 | 폴링 vs 이벤트 | 주의 | 3초마다 nmcli를 7~8회 띄우는 폴링이 상시 돌고, 자식 프로세스 CPU가 4~6%다. |
| 3 | 수명주기 | 주의 | 퇴장·블러는 컴포지터에 맡겨 일관되지만, 팝업과 컨트롤 센터 6개 페이지가 전부 상시 생성된다. |
| 4 | 멀티 모니터 | 주의 | 바가 `Variants` 없이 창 하나라 한 화면에만 뜨고, 핫플러그 처리 코드가 없다. |
| 5 | 입력/포커스 | 주의 | 포커스 모드는 용도별로 맞지만, 토스트·OSD·전원 메뉴가 top 레이어라 전체화면 위에 안 보일 수 있다. |
| 6 | 서비스 대체 | 실패 | 크래시 뒤 잠금이 3회 연속 쉘을 죽였고, 유휴 잠금과 트레이가 없다. |
| 7 | 부재 대응 | 주의 | null 가드는 충실하지만, 자동 재시작 구성이 중복 인스턴스를 만든다. |
| 8 | 디자인 시스템 | 통과 | `Tokens` 참조 2,268회, 남은 리터럴은 색상 240개가 대부분이다. |
| 9 | 외부 제어/유지보수 | 주의 | 버전 고정이 없는데 0.3.1 내부 동작에 의존하고, 홈 경로가 하드코딩돼 있다. |

항목별 보충:

- **1번**: 창은 시작 시 한 번 만들어져 재생성되지 않으므로 창 수명에 따른 상태 유실은 없다. 알림은 리로드를 넘어 유지된다(`keepOnReload` 기본값 true [문서], `lastGeneration` 검사 `NotificationService.qml:198`).
- **3번**: 블러는 레이어룰 `blur-quickshell`(`window-rules.lua:62`)에 맡긴다. QML 쪽 `FastBlur`는 잠금 배경(`LockBackdrop.qml:19`, `:40`, `LockSurfaceContent.qml:375`)에만 있다.
- **5번**: 바는 닫힘 None / 열림 OnDemand / Launch 탭 Exclusive(`shell.qml:1450`), 클릭 통과 마스크와 예약 영역(`exclusiveZone: Tokens.barHeight`, `shell.qml:1444`)이 맞게 잡혀 있다. 팝업 바깥 클릭은 `HyprlandFocusGrab`으로 닫는다.
- **6번**: 잠금은 ext-session-lock(`WlSessionLock`, `LockScreen.qml:1018`)과 PAM을 쓴다. mako·dunst·waybar·swaync는 설치도 실행도 안 돼 있어 데몬 충돌은 없다.

## 3. 발견 사항

### 치명

#### F1. 크래시 뒤 쉘이 중복 실행되고, 그 상태의 잠금이 쉘을 죽인다 [로그]

- **위치**: `~/.config/systemd/user/quickshell.service:13-18` (`Restart=on-failure`, `RestartSec=2`, `KillMode=process`)
- **문제**: 10월 12일 14:46, 15:00, 15:02에 "session lock requested" 0.2초 뒤 메인 프로세스가 status 255로 종료했다. 매번 journal에 "Found left-over process (quickshell)"이 2~3개 찍혔고, 두 인스턴스 로그(`zgy4116smt`, `yny4316smt`)에 같은 시각(15:01:59.966)의 잠금 요청이 남아 있다.
- **원인**: Quickshell 자체 크래시 복구("Quickshell has been restarted")와 systemd 재시작이 둘 다 동작하고, `KillMode=process`가 남은 쉘을 정리하지 않는다. 중복이 잠금 사망의 직접 원인이라는 연결은 [추정]이다. SIGSEGV 코어덤프 3건(PID 215673, 231317, 234105)의 스택은 `pam_fprintd.so`를 지난다. 연쇄의 시작은 14:39의 `FATAL: Tried to show lockscreen surfaces without active lock`이다.
- **영향**: 컴포지터는 잠긴 채 남지만(fail-closed) 해제 UI가 없어 TTY로 가야 한다. 평소에는 바·단축키·알림 서버가 이중으로 뜬다("Could not register notification server" 8회).
- **방향**: 재시작 주체를 하나로 줄이고, 시작 시 단일 인스턴스를 보장한다. 런처 앱을 별도 scope로 띄우면 `KillMode`를 기본값으로 되돌릴 수 있다. 지문 PAM 크래시는 따로 재현해야 한다.
- **참고**: 15:20에 깨끗이 재시작한 뒤로 10월 13일 09:37까지의 잠금·해제 주기는 모두 정상 완료됐다.

### 높음

#### F2. 덮개 닫기가 쉘에만 의존한다 [코드]

- **위치**: `/etc/systemd/logind.conf.d/99-quickshell-lid.conf`, `~/.config/hypr/configuration/keybindings.lua:100`, `shell.qml:1369`
- **문제**: logind는 덮개를 무시하고(`HandleLidSwitch=ignore`), 잠금과 절전은 살아 있는 쉘의 GlobalShortcut만 처리한다.
- **영향**: 쉘이 죽거나 멈춘 상태로 덮개를 닫으면 잠기지도 절전되지도 않은 채 가방에 들어간다.
- **방향**: logind 절전을 백스톱으로 되살리고, 쉘은 지연 inhibitor를 잡아 절전 직전에 잠그게 한다.

#### F3. 유휴 잠금·화면 끄기가 없다 [코드]

- **위치**: 전체 (`IdleMonitor` 사용처 없음, hypridle은 설치만 되고 미실행)
- **영향**: 자리를 비워도 프레즌스 잠금을 켜지 않았다면 세션이 계속 열려 있다.
- **방향**: `Quickshell.Wayland.IdleMonitor`가 0.3.2에 있다 [문서]. 기존 `engage()` 경로에 연결하면 된다.

#### F4. 잠금 중 쉘이 죽으면 복구 경로가 없다 [코드]

- **위치**: `components/LockScreen.qml:30-51`, `~/.config/hypr/configuration/misc.lua`
- **문제**: 잠금 상태는 리로드에서만 유지되는 `PersistentProperties`에 있어, 새 프로세스는 잠그지 않은 상태로 뜬다. `allow_session_lock_restore`도 설정에 없다.
- **영향**: fail-closed 자체는 프로토콜이 보장한다 [문서: "conformant compositors will leave the screen locked"]. 다만 Hyprland의 "lockscreen app died" 화면에서 벗어나려면 TTY가 필요하다.
- **방향**: 잠금 여부를 런타임 파일에도 남겨 시작 시 다시 잠그고, 잠금 복원 옵션의 보안 영향을 검토한다.

#### F5. 잠금 화면이 가만히 있어도 CPU 13%를 쓴다 [측정]

- **위치**: `components/LockSurfaceContent.qml:1117`(후보), `components/LockScreen.qml:384-392`
- **문제**: 잠금 후 입력 없는 155초 동안 쉘 13.1%(메인 3.2%, 렌더 스레드 7.3%, Wayland 이벤트 스레드 2.6%)였다. 무엇이 매 프레임 그리는지는 확인하지 못했다. 지문 인증은 30초마다 타임아웃 후 0.2초 만에 재시작을 무한 반복한다 [로그].
- **영향**: 잠가 두고 절전하지 않는 동안 배터리가 계속 빠지고 지문 센서가 켜져 있다.
- **방향**: welcome 상태에서 도는 애니메이션을 `QSG_RENDER_TIMING`으로 찾아 멈추고, 지문은 입력 활동이 있을 때만 재시작한다.

### 중간

#### F6. 네트워크 상태를 3초마다 프로세스로 폴링한다 [측정]

- **위치**: `components/ConnectivityService.qml:399`, `scripts/connectivity-status.sh`
- **문제**: 한 번에 nmcli 7~8회와 rfkill, awk를 띄운다. 자식 프로세스 CPU가 상시 4.2~6.4%다.
- **방향**: `Quickshell.Networking`이 0.3.2에 있다 [문서]. 블루투스 라디오 상태는 이미 쓰는 `Quickshell.Bluetooth`로 받을 수 있다.

반복 타이머 23개 중 상시 도는 것:

| 위치 | 주기 | 하는 일 | 판단 |
|---|---|---|---|
| `ConnectivityService.qml:399` | 3초 | 스크립트 실행 (nmcli 다수) | 네이티브 모듈로 대체 |
| `PowerProfileService.qml:94` | 5초 | sysfs 파일 2개 읽기 | 가벼움. 유지 가능 |
| `SystemMetrics.qml:278` | 1초 | /proc 파일 2~3개 읽기 | 가벼움. 그래프 히스토리용 |
| `Clock.qml:185`, `DateText.qml:17`, `ControlCenter.qml:271` | 1초 | 시각 갱신 | `SystemClock` 하나로 합칠 수 있음 [문서] |
| `WeatherService.qml:102` | 10분 | 날씨 스크립트 | 적절 |

나머지는 열려 있는 화면에만 묶여 있다(`BluetoothService.qml:87`의 3초 `busctl tree`는 블루투스 탭이 보일 때만).

#### F7. 시스템 트레이가 없다 [코드]

- **문제**: `SystemTray` 사용처가 없는데 kded6가 `org.kde.StatusNotifierWatcher`를 잡고 있다. 앱은 트레이 등록에 성공한 줄 알고 창을 숨긴다.
- **영향**: 트레이로 최소화한 Discord 같은 앱을 다시 꺼낼 방법이 없다.
- **방향**: `Quickshell.Services.SystemTray`로 최소한의 아이콘 목록과 메뉴를 붙인다.

#### F8. 바와 팝업이 한 모니터에 고정돼 있다 [코드]

- **위치**: `shell.qml:1418`(바), `:1965`, `:1989`, `:2053`(팝업의 `screen: center.screen`)
- **문제**: 화면별 생성이 없고 `Variants`는 단축키 10개용(`shell.qml:1237`)뿐이다. 바가 있는 모니터가 빠질 때의 동작은 확인하지 못했다. 잠금 서피스는 화면마다 만들어지고, 주 모니터 판정이 불확실하면 모든 화면에 카드를 띄운다(`LockScreen.qml:1048`).
- **방향**: 바를 `Quickshell.screens` 기준으로 만들고, 팝업은 포커스된 모니터를 따르게 한다.

#### F9. 알림·OSD·전원 메뉴가 전체화면 위에 안 보일 수 있다 [추정]

- **위치**: `components/NotificationToast.qml:445`, `components/SettingsToast.qml`, `components/PowerLaunchpad.qml:174`
- **문제**: 토스트와 OSD는 top 레이어인 바에 붙은 xdg 팝업이고, 전원 메뉴는 레이어 지정이 없다. Overlay를 쓰는 것은 확인 다이얼로그와 벽지 피커뿐이다.
- **방향**: 전체화면 위에서 보여야 하는 것은 Overlay 레이어의 독립 창으로 옮긴다.

#### F10. 알림 처리의 빈틈 [코드]

- 방해 금지가 긴급도를 보지 않는다(`shell.qml:1854`). 배터리 5% 경고도 `notify-send`로 자기 서버를 거치므로(`shell.qml:354`) 같이 막힌다.
- 표시 시간이 발신자의 `expireTimeout`을 무시하고, 긴급 알림도 10초 뒤 숨는다(`NotificationToast.qml:192`).
- 모든 알림을 상한 없이 추적하고 `transient`를 구분하지 않는다(`NotificationService.qml:197`).
- 같은 ID로 교체된 알림은 토스트가 이미 내려갔으면 다시 뜨지 않을 것으로 보인다 [추정: 문서에 교체 동작 설명 없음].
- 히스토리는 리로드에서는 유지되지만 프로세스 재시작에서는 사라진다.
- 갖춰진 것: 액션 버튼, 이미지, 앱별 그룹, 본문 태그 제거와 `Text.PlainText`.

#### F11. 해제 애니메이션 중 덮개를 닫으면 잠금 없이 절전된다 [코드]

- **위치**: `components/LockScreen.qml:633`, `shell.qml:236-240`
- **문제**: `engage()`는 "unlocking" 상태에서 그냥 반환하는데, `runAfterLock`은 이전 주기의 `lockEngagedThisCycle`이 아직 참이라 곧바로 절전을 실행한다. 창은 인증 성공 후 최대 1.6초다.
- **관련**: 절전 게이트가 컴포지터 확인(`secure`)이 아니라 잠금 요청 시점이다(`shell.qml:2041`).
- **방향**: 절전은 `secure`가 참이 된 뒤에만 실행하고, "unlocking" 중의 잠금 요청은 해제를 취소시킨다.

#### F12. polkit 에이전트가 없다 [실행 필요]

- **위치**: `components/PowerProfileService.qml:83`
- **문제**: `pkexec`를 쓰는데 실행 중인 에이전트가 없다. 전원 프로필 전환을 포함해 권한 상승 프롬프트가 뜨지 못할 수 있다.
- **방향**: `Quickshell.Services.Polkit`이 0.3.2에 있다 [문서].

### 낮음

#### F13. 외부 문자열을 서식 있는 텍스트로 그린다 [코드]

- **위치**: `MediaVinyl.qml:170`, `:181`(곡 제목·아티스트), `ControlCenterConnectivityPage.qml:521`(SSID), `ControlCenterBluetoothPage.qml:368`(기기 이름), `ControlCenterNotificationRow.qml:79`(앱 이름), `ControlCenterVolumeRow.qml:74`, `:98`(스트림 이름·제목)
- **문제**: `textFormat` 지정이 없어 기본값 AutoText다. 주변 AP나 기기가 정하는 이름에 태그가 들어가면 Qt가 리치 텍스트로 해석해 원격 이미지를 불러올 수 있다 [추정].
- **방향**: 클립보드에 이미 적용한 `Text.PlainText` 규칙을 외부 데이터 전체로 넓힌다.

#### F14. 버전 고정이 없다 [코드]

- **위치**: `shell.qml:936-940`, `components/LockScreen.qml:27-29`
- **문제**: 잠금 복원이 0.3.1의 형제 순번 복원 동작에 의존하는데, pacman `IgnorePkg`도 버전 pragma도 없다.
- **영향**: 업데이트 한 번에 잠금 복원이 조용히 깨질 수 있다.
- **방향**: 패키지를 고정하거나, 업데이트 후 돌릴 잠금 복원 점검 절차를 둔다.

#### F15. 하드코딩 경로와 어긋난 미디어 키 [코드]

- `/home/hyprhyunwoo` 절대 경로: `shell.qml:1195`, `:1205`, `PowerProfileService.qml:27`, `LyricsService.qml:94`, `keybindings.lua:85-86`, `scripts/local-weather.sh:118-119`. 다른 곳은 `Quickshell.shellDir`을 쓴다.
- 미디어 키는 `playerctl`을 직접 불러(`keybindings.lua:92-95`) `PlayerTargetService`가 고른 플레이어와 다를 수 있다.

#### F16. 전부 상시 생성 [코드/측정]

- 컨트롤 센터 페이지 6개(`ControlCenter.qml:1161-1192`)와 모든 팝업 창이 시작 시 만들어진다. `Loader`/`LazyLoader`는 Settings 페이지, LockPreview, 잠금 커튼 세 곳뿐이다.
- RSS는 281~340MB(PSS 약 190MB), 오버뷰 사용 중 399MB였다.

#### F17. 로그의 반복 경고 [로그]

44개 인스턴스 로그 1,897줄 기준:

| 횟수 | 내용 |
|---|---|
| 24 | `WorkspaceCameraStrip.qml:82`, `:136`의 undefined 접근 (`filter`/`indexOf`) |
| 14 | 블루투스 "Failed to stop discovery … No discovery started" |
| 9 | MPRIS Position 갱신 오류 (플레이어가 사라진 뒤) |
| 8 | 알림 서버 등록 실패 (F1의 중복 인스턴스) |
| 4 | "Quickshell has crashed" (10월 12일) |
| 다수 | `FingerprintPrompt.qml` 경고·로드 실패 (작업 중이던 파일) |

`IpcHandler`는 쓰지 않아 외부 제어는 Hyprland 글로벌 단축키 21개가 전부다.

#### F18. 하드코딩 값 위치 [코드]

`Tokens.qml`·`AppTheme.qml` 밖에 남은 리터럴:

| 종류 | 개수 | 많은 파일 |
|---|---|---|
| 색상 (`"#RRGGBB"`) | 240 | Settings 21, ControlCenter 18, PowerLaunchpad 16, CenterBar 14, NotificationToast 12, WorkspaceCamera 10, MediaVinyl 10 |
| 두 자리 이상 px | 183 | 전반 |
| 타이머 interval | 60 | 전반 (로직 타이머 포함) |
| 숫자 duration | 21 | LockSurfaceContent 9 |
| 숫자 radius | 15 | 전반 |
| 숫자 pixelSize | 3 | SlidingClock, MediaVinyl, CircularGauge |

색상 리터럴 상당수는 주입받는 프로퍼티의 기본값이다.

#### F19. PAM 설정이 hyprlock 패키지 소유 [코드]

- **위치**: `components/LockScreen.qml:876`
- **문제**: `/etc/pam.d/hyprlock`을 쓴다. 그 패키지를 지우면 비밀번호 해제가 불가능해진다.
- **방향**: 전용 PAM 서비스 파일을 두거나, 의존 관계를 문서에 남긴다.

## 4. 먼저 고칠 5개

1. **F1 중복 인스턴스** — 실제로 세 번 연속 잠금을 망가뜨렸고, 한 번의 크래시가 다음 잠금까지 오염시킨다.
2. **F2 덮개 백스톱** — 쉘이 죽은 날 노트북이 잠기지 않은 채 켜져 있게 된다.
3. **F3 유휴 잠금** — 필요한 타입이 이미 있고 기존 잠금 경로에 붙이기만 하면 된다.
4. **F4 잠금 중 크래시 복구** — F1을 고쳐도 크래시는 다시 날 수 있고, 그때 TTY 없이 돌아올 길이 필요하다.
5. **F5·F6 전력** — 잠금 중 13%와 상시 폴링 4~6%는 배터리 시간에 바로 드러난다.

그다음은 F7(트레이)이다.

## 5. 수동 테스트 체크리스트

| 테스트 | 방법 | 기대 결과 |
|---|---|---|
| 중복 인스턴스 | TTY에서 `pkill -SEGV -x quickshell` 후 5초 뒤 `pgrep -c -x quickshell` | 1. 2 이상이면 F1 재현 |
| 크래시 후 잠금 | 위 상태에서 SUPER+L | 잠금 화면이 뜨고 해제까지 된다 |
| 잠금 중 크래시 | 잠근 뒤 TTY에서 쉘에 SEGV | 화면은 잠긴 채 유지되고, 쉘이 돌아오면 해제 UI가 다시 뜬다 |
| 쉘 없이 덮개 | `systemctl --user stop quickshell` 후 덮개 닫기 | 잠기거나 절전된다 (지금은 둘 다 안 될 것) |
| 해제 중 덮개 | 비밀번호 입력 직후 1초 안에 덮개 닫기 | 다시 열었을 때 잠겨 있다 |
| 인증 실패 | 틀린 비밀번호 3회, 지문 불일치 5회 | 잠긴 채 유지되고 faillock 안내가 뜬다 |
| 유휴 CPU | 잠금 전후 각각 `pidstat -t -p $(pgrep -x quickshell) 10 6` | 데스크톱 유휴와 잠금 모두 2% 이하 |
| 모니터 핫플러그 | 외부 모니터 연결, 바가 있는 쪽 분리, 재연결 | 바·토스트가 남은 화면으로 옮겨가고 로그에 에러가 없다 |
| 화면별 배율 | 외부 모니터를 1.5배로 두고 팝업·오버뷰 열기 | 위치와 크기가 어긋나지 않는다 |
| 서스펜드 복귀 | 덮개 절전 후 복귀, 잠근 채 30분 방치 | 잠금 화면이 바로 보이고 바탕화면이 비치지 않는다 |
| 전체화면 위 | 전체화면 영상 중 볼륨 키, `notify-send -u critical t`, SUPER+Space | OSD·토스트·전원 메뉴가 보인다 |
| 알림 교체 | `id=$(notify-send -p a b)`, 토스트가 내려간 뒤 `notify-send -r $id a c` | 토스트가 다시 뜬다 |
| 방해 금지 | DND를 켜고 `notify-send -u critical t` | 긴급 알림은 뜬다 |
| 트레이 | Discord를 닫기 버튼으로 닫기 | 다시 꺼낼 수 있다 |
| polkit | 전원 프로필 타일 클릭, 터미널에서 `pkexec true` | 인증 창이 뜬다 |
| 장치 부재 | `rfkill block bluetooth`, 플레이어 전부 종료, 충전기 뽑기 | 해당 UI가 숨거나 비활성되고 로그에 TypeError가 없다 |

## 부록: 측정 조건과 한계

### CPU·메모리

`/proc/<pid>/task/*/stat`의 스레드별 틱을 5초 창으로 읽고, 각 창에 Hyprland 이벤트 수와 커서 이동 여부를 붙여 조용한 구간만 골랐다. 수치는 1코어 기준이다.

| 구간 | 길이 | 쉘 본체 | 렌더 스레드 | 자식 프로세스 |
|---|---|---|---|---|
| 데스크톱 유휴 (이벤트·커서 이동 없음) | 25초 | 3.5% | 1.0% | 6.4% |
| 잠금 상태 유휴 (welcome, 입력 없음) | 155초 | 13.1% | 7.3% | 4.2% |
| 사용 중 5분 평균 (참고용) | 301초 | 10.6% | — | 7.9% |

- 데스크톱 유휴 구간은 25초뿐이라 표본이 짧다. 위 체크리스트의 유휴 CPU 항목으로 다시 재야 한다.
- 사용 중 평균은 사용자 활동(오버뷰 열기, 워크스페이스 전환)이 섞여 유휴 수치로 쓸 수 없다.
- 상주 자식 프로세스는 `fingerprint-watch.py`, `bluetooth-presence.py` 두 개(각 RSS 약 38MB)다.

### 레이어

| 네임스페이스 | 레이어 | 확인 방법 |
|---|---|---|
| `quickshell` (바, 1920x430) | top | `hyprctl layers` |
| `quickshell-workspace-camera` / `-backdrop` / `-strip` | top | 사용 중 이벤트 스트림 |
| `quickshell-lock-curtain`, `quickshell-lock-preview` | overlay | 코드 |
| 벽지 피커, 전원 확인 다이얼로그 (기본 네임스페이스) | overlay | 코드 |

### 하지 않은 것

- 팝업을 직접 여는 테스트. 측정 도중 09:30에 세션이 잠겨 생략했다.
- 세션 잠금, `power-launchpad`, `power-confirmation` 디스패치. 코드와 기록으로만 봤다.
- 모니터 분리, 서스펜드, 쉘 강제 종료. 체크리스트로 넘겼다.

### 그 밖의 한계

- **줄 번호**: 감사 중 같은 저장소를 다른 세션이 편집하고 있었다. 인용 줄은 보고서 작성 직전에 다시 맞췄지만 이후 몇 줄 밀릴 수 있다.
- **문서 확인 범위**: `WlSessionLock`, `NotificationServer`, `Notification`, 모듈·타입 목록(v0.3.2). 알림 ID 교체 동작과 레이어 서피스의 화면 제거 동작은 문서에 없어 추정으로 남겼다.
- **F1의 인과**: 중복 인스턴스, 잠금 직후 메인 프로세스 종료, `pam_fprintd.so` 스택은 각각 기록으로 확인했다. 셋의 인과 순서는 재현으로 확정해야 한다.
