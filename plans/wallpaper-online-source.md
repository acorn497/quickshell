# 벽지 선택기: 온라인 소스 (2026-10-19)

상태: **1차 구현 (2026-10-20)** — 보드 트레이의 마지막 스택 "Online"(`WallhavenService.qml`).
구현됨: 59(1920x1080 이상·16x9 고정, 칩 없음), 60(Tab으로 Top/Latest/Random 순환, 검색어가 있으면 Relevance),
64(마지막 페이지 한 장 전에 다음 페이지, 인스펙트에서도), 67(F/보드로 끌어놓기 = 저장 후 핀), 70(스택 라벨에 Offline/Rate limited, 클릭 시 재시도).
바꾼 점: 66 대신 미리보기는 디스크에 쓰지 않는다(Qt Image가 Wallhaven URL을 직접 읽음). 저장 위치는 `~/Pictures/Wallpapers/wallhaven/`가 아니라
색인 대상인 `/usr/share/wallpapers/Wallhaven/` — 저장하면 보드에 Wallhaven 폴더 스택이 생기고 최근·팔레트가 로컬과 같아진다.
미구현: 61 Match theme, Wide/Tall 칩.

## 사실 (2026-10-19 실측)
- Wallhaven API `https://wallhaven.cc/api/v1/search`는 키 없이 동작한다. 페이지당 24장, 분당 45회 제한.
- 결과 필드: `id`, `resolution`, `ratio`, `file_size`, `colors`(대표색 5개 hex), `path`(원본), `thumbs.{small,large,original}`.
- 화면: eDP-1 1920×1080, scale 1.

## 골격
- 소스에 **Online** 추가 (Browse / Favorites / Recent / Collections 옆).
- 결과는 기존 덱/그리드에 그대로 흐른다. 카드 이미지는 `thumbs.large`.
- Apply: 원본을 `~/Pictures/Wallpapers/wallhaven/<id>.jpg`로 받은 뒤 `WallpaperService.apply()`. 이후 최근·즐겨찾기·팔레트는 로컬과 동일.
- purity는 SFW(`100`) 고정.

## 채택한 세부안
- **59 화면 맞춤 필터**: 기본 `atleast=1920x1080`, `ratios=16x9`. Wide/Tall/Square 칩은 `ratios`로 매핑.
- **60 정렬 칩**: Top (1M) / Latest / Random / Relevance (`sorting=toplist&topRange=1M`, `date_added`, `random`, `relevance`).
- **61 Match theme**: 현재 액센트와 가장 가까운 Wallhaven 허용 색으로 `colors=` 검색.
- **64 무한 넘김**: 덱 끝 2장 전에 다음 페이지 프리페치.
- **66 캐시/보관 분리**: 미리보기용 원본은 `~/.cache/quickshell/wallhaven/`(용량 상한), 적용하거나 별 누른 것만 보관 폴더로 이동.
- **67 별 = 자동 보관**: 온라인 카드의 별은 다운로드 후 로컬 즐겨찾기로 등록.
- **70 오프라인/제한 상태**: 네트워크 없으면 탭 비활성 + 이유 표시, 429면 "Retry in Ns".

## 보류 (나중에 붙여도 구조 안 바뀜)
62 Similar(`like:<id>`), 63 태그 칩, 65 진행 링, 68 라이브 프리뷰 연동, 69 출처 메타, 71 Today 카드,
72 Bing/APOD/Unsplash 어댑터(Unsplash는 키·시간당 50회·출처 표기 의무), 73 Wallhaven API 키.
