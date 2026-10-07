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
- P3: 구현 완료 / 정적 검증 (실제 잠금·플러그인 재로드는 사용자만) — 잠금 전환 (실제 화면 슬라이드 → 잠금 진입 / 해제 → 슬라이드 복귀). 잠금 테스트는 사용자만.

## 위험
- 플러그인 크래시 = 컴포지터 크래시 = 세션 종료. 실제 세션 첫 로드는 저장 안 된 작업이 없을 때 사용자가 직접.
- Hyprland 업데이트마다 재빌드(내부 함수 훅은 버전마다 깨질 수 있음).
- 잠금 중에는 뒤 화면을 그리지 않는다(ext-session-lock 보안). 슬라이드는 잠금 진입 전/해제 후에만.

## 진행 상황 (2026-10-07)
- P1 완료: 플러그인 본체 (sol). 착지 후 Hyprland 자체 워크스페이스 슬라이드가 남던 문제는 `settleWorkspaceAnimations`로 해결.
- P2 완료: QML 플러그인 모드. 교훈 — 판(컴포지터)과 오버레이(quickshell)를 프로세스 간 예측으로 맞추는 방식은 연타·줌에서 계속 어긋났다. 해결: quickshell이 정지된 띠 서피스(`quickshell-workspace-strip`, 약 7126×437)를 그리고 플러그인이 판과 같은 프레임·같은 변환으로 합성. 사용자 확인: "완벽하다". 화면보다 넓은 레이어 서피스도 문제없이 동작.
- 실제 세션 로드 시 주의: pacman이 Hyprland를 올린 뒤 재시작 전이면 빌드 해시가 달라 플러그인이 스스로 DISABLED 된다(정상 동작). 재로그인 후 로드.
- P3 구현: 별도 `qsslide` 상태 / Lua·dispatcher API / 전체 레이어 포함 라이브 FB / 잠금 이미지 자체 FB 복사 / 2초 홀드·arm 종료. QML은 플러그인 검출을 공유하며 대화형 잠금만 선행 슬라이드, 해제는 잠금 이미지 arm 후 즉시 release한다. 벽지 렌더는 `LockBackdrop`으로 공유한다.
- 남음: 부팅 시 자동 로드 여부, P3 실제 프레임·잠금/해제 육안 검증과 새 플러그인 사용자 재로드.

## P3 안전 경로 리뷰

공통: Scope / WlSessionLock / WlSessionLockSurface 트리는 유지하고 `.visible`을 읽지 않는다. 잠금 타깃은 engageLock, 해제 타깃은 finishUnlock에서만 바꾼다. 전환 이벤트가 없어도 타이머는 독립적으로 실행된다. 플러그인 캡처·출력 경계는 매번 `isSessionLocked()`를 검사한다. 잠긴 동안 CAPTURE는 잠금 서피스만 복사하고 ARMED는 렌더링을 가로채지 않는다.

| 경로 | 전이 및 불변식 확인 |
| --- | --- |
| 슬라이드 잠금 성공 | 대화형 사유 + 플러그인 available → 입력 레이어 → 벽지 준비(최소 32 / 최대 120ms) → locking → covered → engageLock. 1초 타이머는 engage 시작부터 유지(①). lock 이벤트에서 플러그인 데스크톱 합성 즉시 중단(④). secure 뒤 입력 레이어 해제. |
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
