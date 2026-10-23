# 벽지 보드: 온라인 소스 확장 + `/` 검색 모드 (2026-10-21)

요청: "퀵쉘 월페이퍼 검색 소스 대폭 확장 / 월페이퍼 검색 토글 키는 /로 검색모드 진입".
기존 1차 구현은 `plans/wallpaper-online-source.md` (Wallhaven 하나, `WallhavenService.qml`).

## 실측 (2026-10-21, 이 기계에서 curl)
| id | 엔드포인트 | 키 | 검색 | 비고 |
|---|---|---|---|---|
| wallhaven | `https://wallhaven.cc/api/v1/search` | 없음 | O | 기존 그대로 (purity=100, categories=111, atleast=1920x1080, ratios=16x9, 24/page, 45 req/min) |
| commons | `https://commons.wikimedia.org/w/api.php` (generator=search, gsrnamespace=6, prop=imageinfo, iiprop=url\|size\|mime, iiurlwidth=640) | 없음 | O | 검색어에 `filetype:bitmap filew:>1919`를 붙인다. 원본은 수십 MB일 수 있음. UA 필수 |
| openverse | `https://api.openverse.org/v1/images/?q=&aspect_ratio=wide&size=large&mature=false&page=&page_size=24` | 없음 | O | **느림: 첫 호출 10초 초과, 두 번째 ~2초.** 결과에 `url, thumbnail, width, height, filesize, filetype, license, creator` |
| cleveland | `https://openaccess-api.clevelandart.org/api/artworks/?q=&cc0=1&has_image=1&type=Painting&skip=&limit=24` | 없음 | O | CC0 회화. `images.web/print/full.{url,width,height}` |
| bing | `https://www.bing.com/HPImageArchive.aspx?format=js&idx=0&n=8&mkt=<market>` | 없음 | X (피드) | `images[].urlbase` + `_UHD.jpg` = 3840 원본(실측 3.6 MB, 200), `title`, `copyright`. 시장 여러 개를 합치면 수십 장 |
| spotlight | `https://fd.api.iris.microsoft.com/v4/api/selection?placement=88000820&bcnt=4&country=US&locale=en-US&fmt=json` | 없음 | X (피드) | `batchrsp.items[].item`이 **JSON 문자열** → `.ad.landscapeImage.asset`(3840x2160), `title`, `copyright`. 호출마다 무작위 4장, 끝없음 |
| picsum | `https://picsum.photos/v2/list?page=&limit=30` | 없음 | X (피드) | Unsplash 사진. `download_url`(원본), 썸네일 `https://picsum.photos/id/<id>/640/360`. 다운로드는 리다이렉트(`curl -L`) |
| unsplash | `https://api.unsplash.com/search/photos` / `/photos` | Access Key (`Authorization: Client-ID <key>`) | O | 키 없으면 숨김. `urls.raw` + `&w=3840&q=85&fm=jpg` |
| pexels | `https://api.pexels.com/v1/search` / `/v1/curated` | API key (`Authorization: <key>`) | O | 키 없으면 숨김. `src.original`, `src.medium` |
| apod | `https://api.nasa.gov/planetary/apod?count=24&thumbs=false&api_key=<key or DEMO_KEY>` | 선택 (DEMO_KEY) | X (피드) | **느림 ~8초**, DEMO_KEY는 시간당 30회. `media_type=="image"`만, `hdurl` |

제외: Reddit(403), Met(410), Pixabay(일반 키로는 1280px까지만), Konachan(safe 등급도 선정적), ArtStation(원본 경로가 프로젝트별 추가 호출).

## 계약 1 — 헬퍼 `scripts/wallpaper-online.py` (Python stdlib만)
```
python3 scripts/wallpaper-online.py search --source <id> [--query Q] [--sort S] [--page N] [--seed X]
```
- stdout에 JSON 객체 **한 개**, API 오류여도 exit 0 (인자 오류만 exit 2):
```json
{"source":"bing","page":1,"hasMore":false,"seed":"","error":"","retryAfter":0,
 "entries":[{"id":"OHR.VietnamBridge","title":"Winging it over the river","credit":"© … / Getty Images",
             "full":"https://…_UHD.jpg","thumb":"https://…","width":3840,"height":2160,"size":0,"ext":"jpg"}]}
```
- `error`: `""` | `"offline"`(연결/타임아웃) | `"limited"`(429, `retryAfter` 초) | `"failed"`(그 외) | `"nokey"`(키 필요한데 없음).
- `id`는 파일 이름에 쓰이므로 `[A-Za-z0-9_-]`만, 최대 64자.
- 키는 환경 변수로만 받는다 (argv 금지 — `ps`에 보임): `UNSPLASH_ACCESS_KEY`, `PEXELS_API_KEY`, `NASA_API_KEY`(없으면 DEMO_KEY).
- 모든 요청 UA: `gaia-shell/1.0 (Quickshell wallpaper board)`.
- 화면 맞춤 필터는 헬퍼가 적용: 가로/세로 ≥ 1.3, 가로 ≥ 1920 (cleveland만 ≥ 1500). 크기를 모르는 항목(Bing/Spotlight는 고정 3840x2160)은 통과.
- 검색이 없는 피드 소스(bing, spotlight, picsum, apod)에 `--query`가 오면 title/credit에 대한 대소문자 무시 부분 일치로 거른다.
- `--sort`: wallhaven `toplist|date_added|random`(검색어가 있으면 relevance), unsplash `relevant|latest`, 나머지는 무시.
- 각 요청 타임아웃 12초, openverse·apod는 25초.

## 계약 2 — `components/OnlineWallpaperService.qml` (Singleton, `WallhavenService.qml`을 대체·삭제)
기존 WallhavenService의 공개 API를 그대로 유지하고 소스 개념을 더한다. 보드·WallpaperService는 이름만 바꿔 쓴다.
- `readonly property var sources` — 정적 목록, 순서 = 표시 순서:
  `[{ id, label, folder, search: bool, sorts: [{id,label}], keyName: ""|"unsplash"|"pexels"|"apod", keyRequired: bool, keyUrl }]`
  label/folder: Wallhaven, Commons, Openverse, Cleveland, Bing, Spotlight, Picsum, Unsplash, Pexels, APOD.
- `readonly property var availableSources` — `[{id:"all",label:"All"}]` + (Settings에서 끄지 않았고, 키가 필요하면 키가 있는) 소스.
- `property string source: "all"`, `function setSource(id)`, `function cycleSource(step)` (±1, availableSources 순환; 바꾸면 현재 query로 다시 검색).
- `property string query`, `entries`, `loading`, `error`, `retryAt`, `started`, `hasMore`, `byPath`, `saved`, `downloadQueue`, `downloadingPath` — 기존 의미 그대로.
- `search(text)`, `loadMore()`, `retry()`, `cycleSorting()`(현재 소스에 sorts가 없으면 아무것도 안 함), `sortingLabel()`(sorts 없으면 ""), `sourceLabel(id)`, `statusText()`, `isRemote(path)`, `isPending(path)`, `entryFor(path)`, `download(path)`.
- `signal downloaded(string path)`, `signal downloadFailed(string path)`.
- entry 필드: `name, path, folder, size, remote: true, id, source, title, credit, full, thumb, width, height`.
  저장 경로 = `WallpaperService.rootDir + "/" + <소스 folder> + "/" + <source>-<id>.<ext>` (색인이 `-maxdepth 2`라 한 단계 아래여야 한다). 기존 Wallhaven 파일 이름 `wallhaven-<id>.<ext>`과 같게 유지.
- **All**: 사용 가능한 소스를 동시에 호출하고 결과를 소스별 라운드로빈으로 섞는다. **`entries`는 뒤에 붙이기만 하고 이미 내보낸 순서는 절대 바꾸지 않는다** (보드 팬이 페이지 단위로 카드를 이미 깔아 둠). 첫 배치는 모든 소스가 답하거나 2.5초가 지나면 내보내고, 늦게 온 소스는 다음 덧붙이기에 섞는다. 검색어가 있으면 search: true인 소스만 호출. `loadMore()`는 hasMore인 소스마다 다음 페이지.
- 상태: 한 소스라도 결과가 있으면 error는 ""; 모든 소스가 실패하면 대표 오류. 429 소스는 `retryAfter` 동안 건너뜀.
- 다운로드: 기존처럼 `.part`로 받은 뒤 mv. `curl -sSfL -A "<UA>"` (Picsum 리다이렉트, Wikimedia UA).
- 키·끄기: `Preferences.wallpaperOnlineDisabled`(id 배열, 기본 `[]`), `Preferences.wallpaperOnlineKeys`(`{unsplash:"", pexels:"", apod:""}`, 기본 빈 문자열). 헬퍼 Process의 `environment`로 넘긴다.

## 계약 3 — 보드 키 (`components/WallpaperBoard.qml`)
- `property bool searchMode`. **`/`가 토글**: 검색 모드가 아니면 들어가고(빈 칩 + 깜빡이는 커서 + "Search" 자리표시), 검색 모드면 빠져나온다(검색어와 결과는 유지 → F/G/화살표가 다시 단축키로 동작).
- 검색 모드 밖에서는 일반 문자가 검색을 시작하지 않는다 (→ "f로 시작하는 검색 불가" 해소). F = Pin.
- 검색 모드 안: 출력 가능한 문자 + **공백**을 입력(여러 단어 온라인 검색), Backspace 삭제, Esc = 검색어 지우고 검색 모드 종료, ↵ = 포커스된 사진 Inspect, 화살표 이동 유지.
- Online 스택이 열려 있으면: Tab/Shift+Tab = 소스 순환, `O` = 정렬 순환(검색 모드 밖, 소스에 sorts가 있고 검색어가 없을 때). 소스 스트립(알약 줄)을 검색 칩 옆/자리에 표시, 클릭으로 선택.
- 로컬 검색 결과("search" 팬)에서 Tab = 같은 검색어로 Online(All) 검색.
- 힌트 바: 보드에 `/ Search`, 검색 모드에서 `/ Done`, `Esc Cancel`; online에서 `Tab Source`, `O <정렬>`.

## 계약 4 — Settings → Wallpaper → "Online Sources"
소스마다 한 줄: 아이콘/라벨, 켜기 토글(`wallpaperOnlineDisabled`), 키가 있는 소스는 마스킹된 입력칸(`wallpaperOnlineKeys.<keyName>`) + "Get key" 링크(`keyUrl`, `Qt.openUrlExternally`). 키가 필수인데 비어 있으면 줄에 "Needs key".

---

# 2단계 (2026-10-21 저녁): 온라인 검색 = Settings가 변형되는 별도 패널 (M2)

사용자 결정: 보드 안 온라인 검색은 답답하다 → 큰 패널. Settings와 **같은 창이 변형**되지만(M2) 컨트롤 센터처럼 **별도 진입**한다:
Settings 안에는 탐색 패널로 가는 버튼을 두지 않는다. 시안 없이 바로 구현. 진단·후보: 대화 기록(S1 필터 완화, S3 빈 결과 안내, S7 UI).

## 실측
- Wikipedia 철자 제안: `https://en.wikipedia.org/w/api.php?action=query&list=search&srinfo=suggestion&srlimit=1&format=json&srsearch=<q>` →
  `query.searchinfo.suggestion` (malfoid→malfoy, "dracco malfoy"→"draco malfoy", "moutain lake"→"mountain lake"; 한글은 없음).
- Wallhaven "draco malfoy": 필터 없이 2장(둘 다 세로), 16x9 필터로 0장. `ratios=landscape`는 Wallhaven이 지원하는 값.
- Settings는 `PopupWindow`(xdg 팝업, 730×640, 화면 중앙, HyprlandFocusGrab). 레이어보다 위에 그려진다.

## 계약 5 — 헬퍼 추가 (`scripts/wallpaper-online.py`)
- `search`에 `--fit screen|landscape|any` (기본 screen).
  screen = 지금 필터(16:9 근처 1.7–1.8, ≥1920×1080; Wallhaven `atleast=1920x1080&ratios=16x9`),
  landscape = 가로/세로 ≥ 1.25, 가로 ≥ 1920 (cleveland ≥ 1500) (Wallhaven `atleast=1920x1080&ratios=landscape`),
  any = 비율 무관, 긴 변 ≥ 1280 (Wallhaven `atleast=1280x720`, ratios 없음).
- 출력에 `"hidden": N` — 이 페이지에서 API가 줬지만 fit 필터로 빠진 개수. 결과가 0이고 fit이 any가 아니면 any로 한 번 더 물어 그 개수를 `hidden`에 넣는다(Wallhaven은 `meta.total`).
- entry에 `"page"`: 사람용 원본 페이지 URL(없으면 "").
- 새 하위 명령 `suggest --query Q` → `{"query":"…","suggestion":"…"|""}` (위 Wikipedia API, 타임아웃 8초, 실패 시 "").

## 계약 6 — 서비스 추가 (`OnlineWallpaperService.qml`)
- `readonly property var fits: [{id:"screen",label:"Screen"},{id:"landscape",label:"Landscape"},{id:"any",label:"Any"}]`,
  `property string fit` (← `Preferences.wallpaperOnlineFit`, 기본 "screen"), `setFit(id)` → 저장 + started면 다시 검색.
- 검색은 항상 소스 "all"로 해도 되게: 각 소스 요청에 **그 소스의 선택된 정렬**을 넘긴다(`chosenSort(id)`; All이어도).
  `setSort(sourceId, sortId)`, `sortLabelFor(sourceId)`, `sortsOf(sourceId)` 공개.
- `readonly property var sourceStatus` — 현재 검색의 소스별 요약 배열 `[{ id, label, count, loading, error, hidden, hasMore }]`
  (count = 지금까지 entries에 실린 그 소스 결과 수). 소스 순서는 `sources` 순서.
- `function entriesFor(id)` — "all"이면 `entries`, 아니면 그 소스 것만.
- `function loadMore(sourceId)` — 인자가 있으면 그 소스만 다음 페이지.
- `property string suggestion` — 검색어가 있으면 매 검색마다 헬퍼 `suggest`를 돌려 채운다(검색어와 같으면 ""; 낡은 응답 무시).
- entry에 `page` 필드 추가.
- 보드용 기존 API는 유지.

## 계약 7 — 패널 (`Settings.qml` 변형 + 새 `components/WallpaperBrowser.qml`)
- Settings 창에 `property string mode: "settings" | "browser"`. 공개 함수 `openBrowser()`, `toggleBrowser()`, `openSettingsPage(tabIndex)`.
  패널 크기는 mode에 따라 730×640 ↔ `Tokens.wallpaperBrowserWidth`×`Height`(1440×820)로 **안쪽 Rectangle만** 애니메이션; 창(서피스)은 최대 크기로 고정 + 입력 마스크는 패널(`mask: Region { item: panel }`).
- 진입: 글로벌 `quickshell:wallpaper-browser`(키 id `wallpaper_browser`, SUPER+CTRL+W), 보드 서랍의 Online 폴더(보드가 `signal onlineBrowserRequested()`를 내면 shell이 보드를 닫고 패널을 연다).
  Settings 안에는 Browse로 가는 버튼·검색 항목을 두지 않는다. 패널 → Settings 방향(⚙ → Wallpaper 페이지의 Online Sources)은 둔다.
- 패널 구성: 헤더(검색 입력 — 열면 포커스, Fit 세그먼트, 선택 소스에 정렬이 있으면 Sort 세그먼트, 닫기) / 왼쪽 소스 레일(All + 소스: 개수·로딩 점·오류·0건 이유) / 썸네일 격자(무한 스크롤) / 미리보기(패널 안 큰 이미지 + 제목·출처·해상도·라이선스, ←→ 넘기기) / 하단 키캡 힌트(`KeycapHintRow`).
- 0건 안내: "N hidden by Fit: Screen — Show all"(→ fit any), "Did you mean <suggestion>?"(→ 그 검색어로), "Offline"/"Rate limited"/"Needs key".
- 키: 입력란에서 타이핑·Enter(즉시 검색 후 격자로), ↓ 격자로. 격자: 화살표, ↵ 미리보기, S 저장, A 적용, Tab/Shift+Tab 레일 소스, `/`·Ctrl+F 입력란, Esc = 미리보기 닫기 → 입력란 → 패널 닫기.

## 계약 8 — 보드 되돌리기 (`WallpaperBoard.qml`)
- `/` 검색은 로컬 라이브러리만. 검색 팬에 온라인 결과를 섞던 코드, 소스 알약 줄, 검색 팬 Tab=Online 제거.
- Online 폴더를 열면(클릭·↵·↓) 팬 대신 `onlineBrowserRequested()`를 낸다. 저장한 온라인 벽지는 이미 소스 폴더(Wallhaven/Commons/…)에 있다.

---

# 3단계 (2026-10-21 밤): 태그 필터 — 주제 칩 + 사진 태그 (사용자 승인 "태그 그 방향으로 ㄱㄱ")

## 실측
- Wallhaven `categories=010` = 애니만(88k), `q=id:<tagId>` = 정확한 태그 검색(`meta.query = {id, tag}`; id:1863 robot 2705장 vs q=robot 4572장), `colors=000000` 지원.
- Wallhaven 상세 `GET /api/v1/w/<id>` → `data.tags[] = {id, name, alias, category, purity}` (요청 1회).
- Openverse 결과에 `tags[] = {name}` 이 이미 들어 있다.

## 계약 9 — 헬퍼
- `search`에 `--topic <id>` (여러 번 가능, AND). 주제 표는 헬퍼가 소유(`TOPICS`): id·label과 소스별 매핑.
  매핑이 없는 (소스, 주제) 조합은 요청하지 않고 `error: "unsupported"`(엔트리 0, hidden 0)를 낸다 — 서비스는 이것을 오류가 아닌 "건너뜀"으로 다룬다.
  주제 id/label: nature Nature, city City, space Space, anime Anime, art Art, minimal Minimal, dark Dark, animals Animals.
  예: anime → wallhaven `categories=010`(q 없음, 다른 주제 q와 결합 가능), 그 외 소스 unsupported. dark → wallhaven `colors=000000`, commons/openverse 검색어 "night", 피드 소스 제목 키워드. art → cleveland 그대로(기본 q 대신 사용자 q), wallhaven q "artwork", commons "painting", openverse "painting". space → apod 그대로, wallhaven q "space", commons/openverse "galaxy nebula", 피드 키워드. 피드 소스(bing, spotlight, picsum, apod)는 제목/credit 키워드 목록으로 로컬 필터.
  주제 검색어는 사용자 검색어와 공백으로 합친다(Wallhaven은 q, categories, colors를 각각).
- `--wallhaven-tag <id>`: wallhaven만 `q=id:<id>`(사용자 q 대체), 다른 소스는 영향 없음.
- 새 하위 명령 `tags --source <id> --id <entryId>` → `{"tags":[{"name":"robot","wallhavenId":1863}|{"name":"…"}]}`: wallhaven은 상세 API, openverse는 `GET /v1/images/<uuid>/`의 tags(엔트리 id가 대시 없는 uuid이면 복원), 나머지는 `[]`. 7일 캐시.
- 검색 결과 엔트리에 API가 주는 태그가 있으면 `tags: ["…"]`(openverse, unsplash) 포함.

## 계약 10 — 서비스
- `readonly property var topics` (헬퍼 표와 같은 id/label 순서), `property var activeTopics: []`, `toggleTopic(id)`, `clearTopics()` → 다시 검색(전체).
- 모든 검색 요청에 `--topic`들, `exactTag`가 있으면 wallhaven에 `--wallhaven-tag`.
- `sourceStatus` 항목에 `skipped: bool`(unsupported) — 레일은 흐리게, 개수 대신 "—".
- `function searchTag(tag)` — tag = `{name, wallhavenId?}`: query = name, exactTag = tag(wallhavenId 있을 때만), 검색. 사용자가 검색어를 바꾸면 exactTag 해제. `property var exactTag: null`.
- `function requestTags(path)` / `property var tagCache: ({})` (path → 배열; 요청 중이면 `null`이 아닌 `"loading"` 표식) — 엔트리에 `tags`가 이미 있으면 그걸 쓰고, 아니면 헬퍼 `tags` 1회.

## 계약 11 — 패널
- 헤더 아래 주제 칩 한 줄(다중 선택, 켜진 칩은 액센트, 끝에 "Clear"). 키보드: `T`로 칩 줄 포커스(←→, Space/↵ 토글, Esc/↓ 복귀) — 검색창 포커스 중에는 T가 글자.
- 미리보기에 태그 칩(로딩 점 → 칩들). 클릭/↵ → `searchTag(tag)` 후 미리보기 닫고 결과 격자. 검색창에는 `#robot`처럼 보이고, exactTag가 있으면 칩 모양 접두.
- 주제/태그가 켜진 상태의 빈 결과 안내: "No results for Anime + Dark — Clear topics".
