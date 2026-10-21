# Run B result (overlay shell, plan model, desk, shared parts)

Files: components/WallpaperOrganizer.qml, WallpaperOrganizerSlide.qml, WallpaperOrganizerBox.qml,
WallpaperOrganizerTape.qml, Tokens.qml (wallpaperOrganizer* block).

Conventions views must know
- Loader item = table rect (1792x780): view-local coords are mockup page coords minus (64,72).
- Loaded with setSource(url, {organizer}); Name view stays loaded for name/confirm/applying.
- organizer.boxCentre(name) returns window (scene) coords; use view.mapFromItem(null, p.x, p.y).
- Slide: caption = new/main text, caption2 = old name (struck, shown above). Optional imageWidth/imageHeight,
  textFamily/monoFamily (default SF Pro Text / SF Mono; pass organizer fonts).
- Tape: size normal|big|strip|small|label, plain, spread, centered, clickable, clicked().
- Extras: beginNewBox() (root draws dashed slot + input), reclaimFocus(), viewMemory, cleanStart, nameMap().
- Root draws no key-hint row (views do).

Deviations: done card is in-overlay per spec; Esc during opening closes immediately; plan not resettable
mid-session; box row shifts left when 9 boxes so it clears the bin.
Open: none from other files besides contract names; visuals unverified (overlay not opened by design).
