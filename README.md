# Red String

You know the corkboard in every detective show, covered in photos and notes with red string running between them? This is that, as a Mac app.

![The sample case on the cork board](Docs/screenshots/board-cork.png)

> [!NOTE]
> **Heads up: this app is vibe-coded.** I didn't write the code myself. I described what I wanted to Claude (Anthropic's AI, through Claude Code) and kept asking for changes until it felt right. It works and I use it, but nobody has properly reviewed the code, so there will be rough edges. Back up any boards you care about.

## What you can do with it

Pin up typewriter pages, legal pads, index cards, sticky notes and photos, then tie them together with string. The string sags like real yarn, and you can hang little tags off it ("seen together 11:40 PM") or snip it when a lead goes cold. There are 11 string colors, so you can color-code things however you like.

There's a set of rubber stamps too (SUSPECT, ALIBI, DEAD END and so on), Polaroid frames for photos, a dark "Midnight Noir" board if cork isn't your thing, and you can pick your own fonts. It opens with a sample case, *The Harbor Clocktower Mystery*, so you can see how it all fits together.

![The Midnight Noir board](Docs/screenshots/board-noir.png)

Everything you've worked on shows up on the home screen, so getting back to a board is one click:

![The home screen](Docs/screenshots/home.png)

## Installing it

You need a Mac with Apple silicon (M1 or newer) running macOS 14 Sonoma or later.

1. Download **RedString.zip** from this repo.
2. Double-click it to unzip, then drag **RedString** into your Applications folder.
3. Open it.

The first time, macOS will probably say it can't verify the app and refuse to open it. That's because I'm not paying Apple for a developer certificate, not because anything's wrong. To get past it:

1. Click **Done** on the warning.
2. Open **System Settings → Privacy & Security** and scroll down.
3. Next to the message about RedString, click **Open Anyway**, and confirm.

After that it opens normally.

If you're comfortable in Terminal, this does the same thing:

```bash
xattr -dr com.apple.quarantine /Applications/RedString.app
```

## A few tips

- **Drag from one pin to another** to tie a string. Click a string to tag it or change its color. **Option-click** a string to snip it.
- **Double-click** a note to edit it, or a photo to see it full size.
- **Drop photos** straight from Finder onto the board, or paste them with ⌘V.
- **⌘F** searches the board and fades out everything that doesn't match.
- **⌘0** zooms out to fit everything. Pinch or scroll to move around.
- The **house button** in the toolbar takes you back to the home screen.
- Boards save themselves a few seconds after you stop typing. The toolbar shows whether everything is saved.
- **File → Export Case File** saves the board as a PNG or PDF.

![Up close: string, pins, a Polaroid and a stamp](Docs/screenshots/detail.png)

## Building it yourself

If you'd rather build it from the source (or you're on an Intel Mac), you'll need Xcode 16 or later. Open `RedString.xcodeproj` and press **⌘R**. You don't need a developer account.

It's a native app written in Swift with SwiftUI. Boards are saved as `.redstring` files, which are really folders holding a `board.json` file and the board's photos.

## License

I haven't picked a license yet, so for now all rights are reserved.
