# 벽지: 세로 사진 자르기 + 보드에서 삭제 (2026-10-21 밤)

요청: "세로 사진 설치할 때 자르는 기능 추가하고, 월페이퍼 선택기에서 사진 삭제/컨펌 기능 추가, 키는 Del/Enter".

## 이미 있는 것 (재사용)
- `WallpaperService.imageInfo(path)` / `requestImageInfo(path)` — `{width, height}` (magick identify, 온라인 엔트리는 API 크기).
- `WallpaperOrganizerService.remapPaths(pathMap, trashed)` — Preferences의 모든 벽지 경로 키(현재, 즐겨찾기, 최근, 컬렉션, 보드 위치)를 바꾸거나 지운다. 삭제 후 이걸 `({}, [path])`로 부른다.
- 정리기는 `gio trash`만 쓴다(복구 가능). 여기도 같다.
- 보드 적용 경로: inspect → `applyCurrent()`(온라인은 download 먼저) → 셔터 → `WallpaperService.apply(path, "none")`. 패널 적용: `WallpaperService.apply(path)`.

## 계약 A — `WallpaperService.qml` 추가
- `function needsCrop(width, height)` — 화면(1920×1080 기준이 아니라 실제 `Quickshell.screens[0]` 비율)과 비교해 `width/height < 1.6`(세로·정사각·4:3 등)이면 true. 크기를 모르면 false.
- `function cropTo(path, rect)` — rect = 원본 픽셀 `{x, y, w, h}`. `/usr/bin/magick "<path>[0]" -auto-orient -crop WxH+X+Y +repage -quality 92 "<dir>/<stem>-crop.jpg"`(.part로 쓰고 mv; 같은 원본의 이전 crop은 덮어씀). 끝나면 `signal cropped(string source, string output)` 또는 `signal cropFailed(string source)`; 성공 시 `refreshIndex()`.
- `function trash(path)` — 현재 벽지(`lastWallpaperPath`/`currentPath`)면 거부(`trashFailed(path, "current")`). 아니면 `gio trash "<path>"` (+ 같은 이름의 `-crop.jpg`는 건드리지 않음), 성공 시 `WallpaperOrganizerService.remapPaths({}, [path])` + `refreshIndex()` + 썸네일 캐시 항목 정리 → `signal trashed(string path)`; 실패 `trashFailed(path, "error")`.

## 계약 B — 새 `components/WallpaperCropper.qml` (Item, 부모를 채움)
- 입력: `source`(url), `imageWidth`, `imageHeight`, `targetAspect`(화면 w/h), 테마 색(`textColor`, `mutedTextColor`, `accentColor`, `backgroundColor`), `textFamily`.
- 화면: 이미지 전체를 영역에 맞춰(레터박스) 보여 주고, 그 위에 화면 비율의 자르기 프레임(처음엔 들어가는 최대 크기, 세로 사진이면 가로 폭 가득·세로 가운데). 프레임 밖은 어둡게, 프레임 테두리는 액센트 + 3분할 가이드.
- 조작: 드래그로 이동, 휠/`+`/`-`로 크기(이미지 밖으로 못 나감, 최소 = 화면 해상도의 1/2 또는 이미지 크기 한도), 화살표로 이동(Shift = 큰 걸음), `↵` 확정, `Esc` 취소. 하단 키캡 힌트(`KeycapHintRow`): `↑↓←→ Move · +/− Size · ↵ Crop & apply · Esc Cancel`.
- `function start()`(포커스 가져감), `signal accepted(var rect)`(원본 픽셀 정수), `signal cancelled()`.
- 새 inline `component` 금지(라이브 리로드가 깨짐). 새 파일이므로 리로드 감시가 못 볼 수 있다 — 저장 후 리로드 확인.

## 계약 C — 연결
- 패널(`WallpaperBrowser.qml`): Apply(A/버튼/히어로/카드) 시 `needsCrop(entry.width, entry.height)`면 (pending이면 download 먼저) 패널 안에 Cropper를 띄움 → accepted → `cropTo` → `cropped` → `apply(output)`. Esc면 원래 화면으로.
- 보드(`WallpaperBoard.qml`): inspect에서 셔터(↵/Space/클릭)를 누를 때 `needsCrop`(imageInfo)면 셔터 대신 Cropper를 전체 화면(뷰파인더 위, 셔터 아래)에 띄움 → accepted → `cropTo` → `cropped` → 그 output을 inspectPath로 바꿔 기존 셔터 적용 경로를 탐. Esc → inspect로 복귀.
- 보드 삭제: 포커스된 사진(핀, 인화지 카드, inspect 중인 사진)에서 `Del` → 확인 카드("Move to Trash?" + 파일 이름 + 작은 썸네일, `↵ Delete · Esc Cancel`) → `↵` → `trash(path)` → `trashed`면 보드에서 그 사진을 치우고(핀이면 핀 해제 애니메이션, 인화지면 카드 제거, inspect면 다음 사진으로 넘기거나 보드로 복귀) 알림 "Moved to Trash". 현재 벽지면 "Current wallpaper can't be deleted". 온라인 pending 항목은 삭제 대상 아님. 키캡 힌트에 `Del Delete` 추가(공간이 모자라면 덜 중요한 것을 뺀다).

---

# 2단계 (2026-10-21 밤): 비파괴 자르기 — 파일을 새로 만들지 않고 범위만 저장

사용자: "사진 자른걸 새로 저장하지 말고, 월페이퍼를 새로 받을 때 범위를 정하게 하고, 선택기에서 표시할 땐 잘린 범위를 표시하도록 해줘.
그리고 인스펙트 모드에서 자르기가 가능한 월페이퍼는 새 위치를 지정할 수 있게 해주고, 이미지 샘플링도 지정된 범위 내에서만 샘플링 하도록 수정"

## 사실
- awww 0.12.1 `img`에는 임의 영역 자르기가 없다(`--resize crop` + `--crop-gravity` 9방향뿐). 그래서 표시용 사본은 캐시에 만든다 —
  라이브러리(`/usr/share/wallpapers`)에는 아무것도 새로 쓰지 않는다.
- 현재 벽지를 그리는 곳: `LockBackdrop`/`LockSurfaceContent`(← `LockScreen.lastWallpaperPath`), `WorkspaceCamera`(+ `WorkspaceBackdropContent`, 오버뷰 배경), 보드 `baseImage`, shell.qml `applyLastWallpaper()`(부팅 시 awww), 액센트 샘플러 2곳(shell.qml `dynamicAccentProcess`, `WallpaperService.queuePalette`). 썸네일 = `scripts/wallpaper-thumbs.sh`(480×270 가운데 자르기).

## 계약 D — 저장·렌더 (`WallpaperService.qml`, `Preferences.qml`, `WallpaperOrganizerService.qml`)
- `Preferences.wallpaperCrops`: `{ "<원본 경로>": { x, y, w, h, iw, ih } }` (EXIF 방향 적용 후 픽셀; iw/ih = 그때의 이미지 크기, 다르면 무시). 기본 `{}`.
  `WallpaperOrganizerService.remapPaths()`가 이 키도 옮기고 지운다(벽지 경로를 저장하는 키 규칙).
- `cropFor(path)` → rect 또는 null. `setCrop(path, rect)` → 저장 + 렌더, `clearCrop(path)`.
- 렌더: `~/.cache/quickshell/wallpaper-crops/<sha1(path + mtime + rect)>.jpg` = `magick "<path>[0]" -auto-orient -crop WxH+X+Y +repage -resize '3840x2160>' -quality 92`,
  같은 키로 `...-thumb.jpg`(480×270). 한 번에 하나, `.part` → mv. 끝나면 `signal cropRendered(string path)`; `cropRevision` 정수 프로퍼티를 올려 바인딩이 다시 읽게 한다.
- `displayPath(path)` — 크롭이 있고 렌더가 있으면 캐시 파일 경로, 아니면 원본(크롭은 있는데 캐시가 없으면 렌더를 걸고 그동안 원본). `displayUrl(path)` = file URL 버전.
  `thumbFor(path)`는 크롭 썸네일이 있으면 그걸 준다.
- `apply(path, …)`: `Preferences.lastWallpaperPath`는 **원본 경로**로 남기고 awww에는 `displayPath`를 넘긴다(크롭 렌더가 아직이면 끝난 뒤 적용). 액센트 샘플링(`queuePalette`, 팔레트 캐시 키)도 `displayPath` 기준 — 캐시 키에 크롭 키가 들어가야 범위를 바꾸면 다시 샘플링된다.
- 1단계의 `cropTo()`(라이브러리에 `-crop.jpg` 쓰기)와 `Cropped/` 폴백은 **삭제**. `needsCrop`, `trash`, EXIF 방향 처리는 유지.

## 계약 E — 소비처
- shell.qml: `displayWallpaperPath` = `WallpaperService.displayPath(lastWallpaperPath)`(cropRevision 의존) → LockScreen·WorkspaceCamera에 넘기는 경로, `applyLastWallpaper()`의 awww 경로, `dynamicAccentProcess` 입력. 보드·정리기의 `currentPath`(정체성)는 원본 그대로.
- `WallpaperCropper.qml`: `initialRect` 프로퍼티(있으면 그 위치·크기로 시작) 추가.
- 보드: 인화·핀·인화지 카드·inspect 표시는 `thumbFor`/`displayUrl`로 잘린 범위를 보여 준다. inspect에서 `needsCrop`인 사진은 `C`(Crop) 키로 Cropper를 띄워 위치를 다시 정한다(`initialRect` = 현재 크롭) → `setCrop`, 적용은 안 함. 셔터 적용 시 크롭이 아직 없으면 지금처럼 Cropper를 먼저 → `setCrop` → 원본 경로로 적용. 힌트에 `C Crop`(needsCrop일 때만).
- 패널: 온라인 사진을 **받을 때**(Save `S`, Apply `A`) `needsCrop`(엔트리 크기)이면 Cropper를 먼저(원격 이미지로 띄움) → 확정하면 download → `setCrop(savedPath, rect)` → (Apply면) `apply(savedPath)`. Esc면 받지 않는다. 로컬(이미 받은) 사진의 Apply는 크롭이 없을 때만 Cropper.
