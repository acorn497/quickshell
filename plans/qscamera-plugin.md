# qscamera — 전용 Hyprland 플러그인 계획

- 작성: 2026-10-07 · 결정: 사용자 ("전용 플러그인으로 가자")
- 목적: 컴포지터가 실제 워크스페이스를 줄여/옮겨 그리게 해서 (1) WorkspaceCamera의 진짜 줌아웃, (2) 잠금 전환 때 실제 화면이 내려가는 효과를 만든다.
- 출발점: hyprland-plugins `b6e0805`(2026-05-05, Lua 호환판)의 hyprexpo — 공식 저장소에서는 2026-05-12 "unmaintained"로 제거됨. 0.56.2 헤더로는 그대로 빌드되지 않음(헤더 경로 이동) → 포팅 필요.

## 구조
- 위치: `hypr-plugin/qscamera/` (이 저장소에서 버전 관리, 빌드 산출물은 무시).
- 플러그인이 맡는 것: 렌더링(워크스페이스 판 띠 + 카메라 변환 + 애니메이션)과 상태 이벤트.
- QML이 맡는 것: 입력(키보드·포인터), 마커, 운반 고스트, 배치 예고 윤곽, Follow 칩. 플러그인 모드에서 카메라 서피스는 투명해지고 판·미리보기를 그리지 않는다.
- 연결: QML → 플러그인은 `hl.plugin.qscamera.*` Lua 함수(hyprctl eval), 플러그인 → QML은 socket2 이벤트(`qscamera>>…`, 프레임마다 변환값).
- 플러그인이 없으면 지금의 ScreencopyView 방식으로 그대로 동작(폴백).

## 단계
- P1 (gpt-6.1-sol): 플러그인 본체 — 0.56.2 포팅, 띠 렌더, 변환 애니메이션, Lua API, 이벤트, 빌드. QML 변경 없음.
- P1 검증: 중첩 Hyprland(최소 설정)에서 먼저 로드·조작 테스트 → 통과하면 사용자가 실제 세션에 로드.
- P2: QML 플러그인 모드 통합 (luna 시도).
- P3: 구현 완료 / 중첩 GPU 검증 통과 / 실제 세션 재확인 대기 — 잠금 전환 (실제 화면 슬라이드 → 잠금 진입 / 해제 → 슬라이드 복귀). 잠금 테스트는 사용자만.

## 위험
- 플러그인 크래시 = 컴포지터 크래시 = 세션 종료. 실제 세션 첫 로드는 저장 안 된 작업이 없을 때 사용자가 직접.
- Hyprland 업데이트마다 재빌드(내부 함수 훅은 버전마다 깨질 수 있음).
- 잠금 중에는 뒤 화면을 그리지 않는다(ext-session-lock 보안). 슬라이드는 잠금 진입 전/해제 후에만.

## 진행 상황 (2026-10-07)
- P1 완료: 플러그인 본체 (sol). 착지 후 Hyprland 자체 워크스페이스 슬라이드가 남던 문제는 `settleWorkspaceAnimations`로 해결.
- P2 완료: QML 플러그인 모드. 교훈 — 판(컴포지터)과 오버레이(quickshell)를 프로세스 간 예측으로 맞추는 방식은 연타·줌에서 계속 어긋났다. 해결: quickshell이 정지된 띠 서피스(`quickshell-workspace-strip`, 약 7126×437)를 그리고 플러그인이 판과 같은 프레임·같은 변환으로 합성. 사용자 확인: "완벽하다". 화면보다 넓은 레이어 서피스도 문제없이 동작.
- 실제 세션 로드 시 주의: pacman이 Hyprland를 올린 뒤 재시작 전이면 빌드 해시가 달라 플러그인이 스스로 DISABLED 된다(정상 동작). 재로그인 후 로드.
- P3 구현: 별도 `qsslide` 상태 / Lua·dispatcher API / 전체 레이어 포함 라이브 FB / 잠금 이미지 자체 FB 복사 / 2초 홀드·arm 종료. QML은 플러그인 검출을 공유하며 대화형 잠금만 선행 슬라이드, 해제는 잠금 이미지 arm 후 즉시 release한다. 벽지 렌더는 `LockBackdrop`으로 공유한다.
- 남음: 부팅 시 자동 로드 여부, P3 잠금 구성 요소 수정 후 실제 잠금/해제 육안 재확인. 새 플러그인 실제 세션 재로드와 중첩 GPU 검증은 완료.

## P3 안전 경로 리뷰

공통: Scope / WlSessionLock / WlSessionLockSurface 트리는 유지하고 `.visible`을 읽지 않는다. 잠금 타깃은 engageLock, 해제 타깃은 finishUnlock에서만 바꾼다. 전환 이벤트가 없어도 타이머는 독립적으로 실행된다. 플러그인 캡처·출력 경계는 매번 `isSessionLocked()`를 검사한다. 잠긴 동안 CAPTURE는 잠금 서피스만 복사하고 ARMED는 렌더링을 가로채지 않는다.

| 경로 | 전이 및 불변식 확인 |
| --- | --- |
| 슬라이드 잠금 성공 | 대화형 사유 + 플러그인 available → 전체 잠금 UI를 그리는 입력 차단 레이어 → 벽지 준비(최소 32 / 최대 120ms) → locking → covered → engageLock. 전환 레이어의 UI는 입력·reveal/retract·PAM 전이를 구동하지 않는다. covered 뒤 secure 서피스도 같은 UI를 즉시 표시해 연속성을 유지한다. 1초 타이머는 engage 시작부터 유지(①). lock 이벤트에서 플러그인 데스크톱 합성 즉시 중단(④). secure 뒤 입력 레이어 해제. |
| 명령 무시 / 실패 | 150ms locking ACK 부재 또는 failed → 레이어 해제 / slide_end → 기존 grim. 안전 타이머를 다시 시작하지 않으므로 grim이 멈춰도 원래 1초 안에 engageLock(①). |
| 플러그인 중도 종료 / 침묵 | failed/done은 grim 폴백; 이벤트가 완전히 멎으면 1초 engageLock(①). 플러그인이 살아 있으면 lock listener와 캡처·출력 검사 모두 중단(④). 네이티브 코드의 치명적 크래시가 컴포지터 자체를 종료하는 경우는 QML 타이머로 보장할 수 없으며 실제 크래시 테스트를 하지 않는다. |
| lid-close / lock-suspend | lid 및 그 밖의 비대화형 사유는 기존 grim → engageLock → 기존 lockEngagedThisCycle 기반 suspend 연결. 슬라이드 대기 없음(③), 1초 백스톱 유지(①). 대화형 프리락 도중 lid가 오면 슬라이드를 취소하고 grim으로 즉시 전환. |
| 해제 성공 | PAM 성공 시 1.6초 backstop 시작 → 500ms beat → locked 상태의 lock surface 복사 → armed → finishUnlock → 첫 unlocked frame p=1 → 720ms retract. release는 애니메이션보다 앞서며 백스톱 이내(②), 잠긴 중 데스크톱 합성 없음(④). |
| 해제 플러그인 침묵 / 실패 | 150ms armed ACK 부재 또는 failed/done → slide_end → 기존 retractAnim → finishUnlock. 정상 완료는 약 500+150+720=1370ms, 렌더/애니메이션이 멈추면 기존 1600ms backstop(②). 늦은 armed 이벤트는 pending guard로 무시. |
| 잠긴 중 Quickshell 리로드 | persisted lockHeld 유지, PAM·unlock 전이 초기화, covered welcome 복구, 재인증 요구. 이전 arm 정리와 플러그인 2초 만료가 독립적으로 동작하고 locked 동안 live pass는 불가(④). 인증 성공 세대가 폐기되는 기존 복구 규칙을 유지한다. 프리락 중 리로드도 persisted lockPending으로 즉시 잠금(①). |
| 플러그인 없음 / DISABLED | 레이어를 생성하지 않고 슬라이드 API를 호출하지 않는다. 기존 grim·120/600ms reveal gate·500ms beat·720ms retract·1초/1.6초 backstop 그대로(⑤). 프리뷰의 새 계약 값은 false / no-op이므로 기존 서피스 안 전환 그대로. |

빌드·QML lint·리로드 로그와 잠금을 실행하지 않는 상태 함수 모의 실행으로 검증한다. 실제 GPU 출력, 첫 프레임 픽셀 일치, 입력 grab, PAM/잠금 프로토콜 왕복 및 플러그인 강제 종료는 이 검증 범위 밖이다.


### P3 검증 결과
- `make -C hypr-plugin/qscamera`: 성공, 컴파일 경고 0개. `make -C hypr-plugin/qscamera check`: 슬라이드 지오메트리 포함 PASS.
- PATH의 Qt5 qmllint 및 `/usr/lib/qt6/bin/qmllint -I . -I /usr/lib/qt6/qml`: 둘 다 종료 코드 0. Qt6는 기존 Singleton / 외부 id / Quickshell 타입 메타데이터 경고를 출력하므로 경고 0이라고 주장하지 않는다.
- 실제 QML 함수·타이머 본문을 Node VM에서 fake Process / lock persistence / clock으로 실행: 8개 묶음 PASS. 커맨드·잠금·PAM은 실제 실행하지 않았다.
- 마지막 QML 저장 이후 최신 Quickshell 로그의 Configuration Loaded와 수정 파일 QML 경고/오류 부재 확인. 실제 잠금·hyprctl·플러그인 로드/언로드는 실행하지 않았다.

### 후속 실기 검증 (2026-10-07)
- 새 빌드 0.2.0 SHA-256: `99283f82eac8fc4f5af40d900ce75c0f07e1bf02548b97edc9799d6033d892f8`.
- `make check` PASS. 격리 중첩 Hyprland에서 기본 GPU 캡처 → 로드 → open(1) → pan(2..10) → land(1) → close → unload → IPC/출력 생존 확인 PASS. 실제 Wayland 출력에서 프레임 캡처와 opening/overview/panning/landing/closed 104개 이벤트를 확인했다. 보조 headless 출력에서도 별도 PASS.
- 중첩 실행 주의: 런타임은 짧은 전용 경로 `/tmp/qsct`(Unix 소켓 길이 제한). 기본 실행은 Aquamarine의 비활성 libseat 세션 때문에 플러그인 로드 전부터 렌더/캡처가 멈췄다. 테스트 프로세스에만 `LIBSEAT_BACKEND=seatd`, `SEATD_SOCK=/tmp/qscamera-no-seatd.sock`을 지정해 장치 세션을 만들지 않도록 하니 Wayland GPU 렌더가 진행됐다. 실제 세션 환경/설정은 바꾸지 않았다.
- 증거와 재현 스크립트: `/tmp/qscamera-resume/{smoke.py,result.log,events.log,nested.log}` (임시 파일). 첫 성공 전에는 실제 세션 새 빌드를 로드하지 않았다.
- 통과한 동일 바이너리로 실제 세션의 기존 0.1.0을 언로드하고 0.2.0 재로드 완료. `plugin list -j`에서 활성 0.2.0, `configerrors` 비어 있음 확인.
- 15:40 사용자 실제 잠금·해제에서 locking/covered/armed/unlocking/done 및 PAM 성공을 확인했으나, 사용자는 슬라이드 중 잠금 구성 요소가 안 보인다고 보고했다. 원인: `LockCurtainLayer`가 벽지(`LockBackdrop`)만 그렸고 실제 UI는 secure 서피스에서 나중에 생성됐다.
- 수정: `LockCurtainLayer`도 `LockSurfaceContent`를 공유한다. `compositorCurtain` 모드에서 UI와 배경은 처음부터 완전히 보이고, 입력 및 reveal/retract 상태 변경은 비활성화한다. secure 서피스 핸드오프에서 추가 UI fade를 제거했다. 네이티브 플러그인 바이너리는 변경하지 않았다.
- 수정 후 Qt5/Qt6 qmllint 종료 코드 0(기존 Qt6 경고는 존재), 실제 Quickshell `Configuration Loaded`/새 오류 부재. 인증 없는 가짜 컨트롤러로 중첩 Wayland `slide_lock` 중간/covered 프레임을 캡처해 시계·카드·배터리·미디어·단축키 및 아이콘 표시 확인. locking/covered/done, 카메라 회전·언로드·IPC 생존 PASS. 증거: `/tmp/qscamera-resume/{ui-smoke.py,ui-result.log,curtain.log,curtain-mid.png,curtain-covered.png}`.
- 사용자 실제 잠금/해제 육안 **재확인 대기**. P3 실기 완료로 표시하지 않는다. 15:31~15:33의 잠금 기록은 이전 0.1.0에서 ACK 타임아웃 폴백한 것이므로 새 빌드 성공 증거가 아니다.

### P3 추가 수정 / 0.2.1 (2026-10-07)
- 사용자 재검사에서 잠금 진입 끝에 워크스페이스가 깜빡이고 해제 시작에 구성 요소가 사라지는 두 문제가 확인됐다.
- 깜빡임 원인: 플러그인이 lock 이벤트에서 즉시 슬라이드를 끝내지만 Hyprland의 native renderer는 첫 잠금 버퍼가 제출될 때까지 데스크톱을 그릴 수 있다. `HANDOFF`를 추가해 lock 이벤트에서 desktop FB를 즉시 해제하고, native locked 프레임 또는 opaque missing-lock primer 준비까지 잠금 UI만 덮어 그린다. 이 상태에서는 데스크톱 캡처·텍스처 출력이 없다.
- 해제 UI 누락 원인: WlSessionLockSurface 생성 시 0×0에서 `curtain.y=0`을 대입해도 이후 height 바인딩이 다시 적용돼 `y=-1080`이 됐다. 잠긴 정착 상태의 UI는 y=0에 보이지만 unlocking에서 curtain.y를 따라 모두 화면 밖으로 이동해 캡처에서도 빠졌다. `startsCovered` 초기 플래그로 late-size 이후에도 y=0을 유지한다. 잠금 이미지 복사는 기존 native surface-tree 렌더 경로를 유지한다.
- 새 0.2.1 SHA-256: `c2ca6ea3c9fc456c10b2e155948a228acdb9f23f6e7bbed792347d75fefe28d8`. 별도 후보 파일로 빌드해 기존 실제 세션의 매핑된 바이너리를 덮어쓰지 않았다. 경고 0 / geometry check PASS.
- 중첩 카메라 1..10 / 로드·언로드·생존 PASS. 중첩에서만 가짜 컨트롤러와 WlSessionLock을 사용해 잠금 프로토콜 왕복까지 실행했다(실제 세션 잠금/PAM 아님). `locking/covered/handoff/done/armed/unlocking/done` 확인. native curtain 좌표는 수정 전 -1080 → 수정 후 0. unlock-start 이미지의 시계/날짜 밝은 픽셀 3.7123%와 card/media/battery/hints를 확인했고 중간 프레임에서도 함께 이동했다.
- 통과한 동일 바이너리를 atomic replace 후 실제 세션에 재로드. 활성 0.2.1 / configerrors 없음 / QML Configuration Loaded 확인. **사용자 최종 육안 재검사 대기**.
- 증거 영구 복사 위치: `~/.local/state/quickshell-ui-rework/qscamera-20261007/` (테스트 스크립트·로그·프레임). 원본 실행 위치는 `/tmp/qscamera-resume/`.
