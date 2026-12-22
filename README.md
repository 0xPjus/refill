<div align="center">

<img src="docs/icon.webp" width="112" alt="Refill's icon">

<h1>Refill</h1>

<p><b>See how much Claude you have left, in your Mac's menu bar.</b><br>
Your 5-hour and weekly limits, and when they fill up again.</p>

<p><a href="https://github.com/0xPjus/refill/releases/latest/download/Refill.dmg"><img src="docs/download.webp" width="348" alt="Download Refill for macOS 14 or newer"></a></p>

<p>
<img src="docs/vibecoded.webp" height="34" alt="Vibecoded with Claude">
<img src="docs/free.webp" height="34" alt="Free and open source">
<img src="docs/mac.webp" height="34" alt="Works on Apple silicon and Intel">
</p>

<img src="docs/hero.webp" width="100%" alt="Refill in the menu bar: the 5-hour limit fills up, turns orange and red, then resets">

</div>

> [!NOTE]
> **Refill is 100% vibecoded with Claude**, which feels right for this one. I come up with the ideas, try things out and say what should change. Claude, Anthropic's AI, writes all of the code. I'm telling you up front so you know what you're installing, and all of the code is here if you want to look.

## What it does

<img src="docs/levels.webp" width="100%" alt="Three panels: plenty left in mint, running low in orange, almost out in red">

- Your 5-hour and weekly limits, always in the menu bar
- Click for the bars, the time left until each reset, and extra usage if you have it
- Orange from 70%, red from 90%, so you notice before it runs out
- New numbers every 3 minutes, when your Mac wakes up and each time you open it

> [!IMPORTANT]
> **Refill is unofficial.** It reads the same numbers as the usage page on claude.ai, from an address Anthropic doesn't document, so it can stop working at any time. [Anthropic's consumer terms](https://www.anthropic.com/legal/consumer-terms) also don't allow automated access to claude.ai unless Anthropic permits it. Decide if you're okay with that before you use it.

## Install

1. [**Download Refill**](https://github.com/0xPjus/refill/releases/latest/download/Refill.dmg), open the file and drag Refill into Applications.
2. Open Refill. The first time, macOS says it couldn't check the app, because I don't have a paid Apple developer account. Press **Done**, not Move to Trash.
3. Open **System Settings > Privacy & Security**, scroll down until you see Refill and press **Open Anyway**. You only do this once.
4. Refill opens its panel. Press **Sign in** and choose **Continue with email**, because signing in with Google often fails inside apps. If you get a link by email, right-click it, copy it and paste it at the bottom of the window.
5. If macOS asks whether Refill can find devices on your local network, press **Don't Allow**. Refill doesn't need it; the sign-in page can set that question off.

It needs macOS 14 or newer and a Claude plan with usage limits.

<details>
<summary><b>How do I know the download is what's in this repo?</b></summary>
<br>

GitHub builds every download from the code on this page, and you can [read each build](https://github.com/0xPjus/refill/actions). To check your copy with [GitHub's command line tool](https://cli.github.com):

```sh
gh attestation verify ~/Downloads/Refill.dmg --repo 0xPjus/refill
```

</details>

## Privacy

- You sign in on claude.ai's own page. Refill never reads your password.
- The sign-in stays on your Mac, in a place only Refill uses. **Sign out** in the panel deletes it.
- Refill asks claude.ai for your usage and nothing else. It doesn't read your chats.
- There's no tracking and no server of mine.

To remove it, press Sign out, then Quit, and move Refill from Applications to the Trash.

Found a bug or have an idea? [Open an issue](https://github.com/0xPjus/refill/issues).

## Build it yourself

You need Xcode 16 or newer. An app you build yourself opens right away, without the Open Anyway step.

```sh
git clone https://github.com/0xPjus/refill.git
cd refill
./build.sh install
```

[MIT License](LICENSE). Refill isn't made by or affiliated with Anthropic or Apple. Claude is a trademark of Anthropic.

More apps like this: [Isla](https://github.com/0xPjus/isla), [Volt](https://github.com/0xPjus/volt) and [Rotation](https://github.com/0xPjus/rotation).
