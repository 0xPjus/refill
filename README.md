<p align="center"><img src="docs/hero.webp" width="100%" alt="Any Claude left? A soda glass empties while Refill's real numbers in a Mac's menu bar climb from 42% to 78% to 93%, turning orange and then red. The limit resets and the glass is full again: Refill!"></p>

<p align="center"><a href="https://github.com/0xPjus/refill/releases/latest/download/Refill.dmg"><img src="docs/download.webp" width="360" alt="Download Refill"></a></p>

<h3 align="center">100% vibecoded with Claude</h3>

<p align="center">The app is free and open source. It runs on macOS 14 or newer, Apple silicon and Intel.<br>
It's unofficial, so read <a href="#before-you-sign-in">Before you sign in</a> first.</p>

Refill shows how much of your Claude plan you've used, right in your Mac's menu bar: the 5-hour limit, the weekly limit and when they fill up again.

I come up with the ideas, try things out and say what should change. Claude, Anthropic's AI, writes all of the code, which feels right for this one. I'm telling you up front so you know what you're installing, and all of the code is here if you want to look.

<p align="center"><img src="docs/board.webp" width="100%" alt="On the menu bar today. Plenty: 5h 42%, W 31%. Sip slowly: 5h 78%, W 54%, in orange. Last drops: 5h 93%, W 71%, in red."></p>

`5h` is your 5-hour limit and `W` is your week. The numbers turn orange from 70% and red from 90%, so you notice before you run out.

The app counts what you've used and the glasses show what's left. The app in these pictures is the real one, only the usage is made up.

<p align="center"><img src="docs/reset.webp" width="49%" alt="Next refill at 11:54 AM. A diner clock says 11:54, and Refill says the 5-hour limit resets in 2h 13m, at 11:54 AM."> <img src="docs/week.webp" width="49%" alt="One pitcher a week. Refill says 31% of the weekly limit is used and that it resets on Thursday at 3:45 PM. The pitcher is still 69% full."></p>

Click the numbers to see the bars, the time left until each reset and the time on the clock when it happens.

<p align="center"><img src="docs/check.webp" width="100%" alt="Check, please. Refill's panel on a diner's guest check: 5-hour limit 93%, weekly limit 71%, extra usage $4.50 of $20."></p>

If you have extra usage, that's on the bill too.

<p align="center"><img src="docs/cookies.webp" width="49%" alt="Cookies stay in the jar. Refill's panel says: you sign in on claude.ai itself, and the login stays on this Mac."> <img src="docs/fresh.webp" width="49%" alt="Fresh every 3 minutes. A soft-boiled egg above Refill's panel, with its refresh button."></p>

You sign in on claude.ai's own page, and the sign-in stays on your Mac. Refill never reads your password or your chats. It gets new numbers every 3 minutes, when your Mac wakes up and each time you open it.

## Before you sign in

**Refill is unofficial.** It isn't made by or affiliated with Anthropic. It reads the same numbers as the usage page on claude.ai, from an address Anthropic doesn't document, so it can stop working at any time.

[Anthropic's consumer terms](https://www.anthropic.com/legal/consumer-terms) also don't allow automated access to claude.ai unless Anthropic permits it. Decide for yourself if you're okay with that before you use it.

## Install

1. [**Download Refill**](https://github.com/0xPjus/refill/releases/latest/download/Refill.dmg), open the file and drag <img src="docs/icon.webp" width="22" align="top" alt="Refill's icon"> Refill into Applications.
2. Open Refill. The first time, macOS says it couldn't check the app, because I don't have a paid Apple developer account. Press **Done**, not Move to Trash.
3. Open **System Settings > Privacy & Security**, scroll down until you see Refill and press **Open Anyway**. You only do this once.
4. Refill opens its panel. Press **Sign in** and choose **Continue with email**, because signing in with Google often fails inside apps. If you get a link by email, right-click it, copy it and paste it at the bottom of the window.
5. If macOS asks whether Refill can find devices on your local network, press **Don't Allow**. Refill doesn't need it; the sign-in page can set that question off.

You need macOS 14 or newer and a Claude plan with usage limits.

<details>
<summary><b>What Refill can see, and how to remove it</b></summary>
<br>

- You sign in on claude.ai's own page. Refill never reads your password.
- The sign-in stays on your Mac, in a place only Refill uses. **Sign out** in the panel deletes it.
- Refill asks claude.ai for your usage and nothing else. It doesn't read your chats.
- There's no tracking and no server of mine.

To remove it, press Sign out, then Quit, and move Refill from Applications to the Trash.

</details>

<details>
<summary><b>How do I know the download is what's in this repo?</b></summary>
<br>

GitHub builds every download from the code on this page, and you can [read each build](https://github.com/0xPjus/refill/actions). To check your copy with [GitHub's command line tool](https://cli.github.com):

```sh
gh attestation verify ~/Downloads/Refill.dmg --repo 0xPjus/refill
```

</details>

<details>
<summary><b>Build it yourself</b></summary>
<br>

You need Xcode 16 or newer. An app you build yourself opens right away, without the Open Anyway step.

```sh
git clone https://github.com/0xPjus/refill.git
cd refill
./build.sh install
```

</details>

Found a bug or have an idea? [Open an issue](https://github.com/0xPjus/refill/issues).

More apps like this: [Isla](https://github.com/0xPjus/isla), [Volt](https://github.com/0xPjus/volt) and [Rotation](https://github.com/0xPjus/rotation).

[MIT License](LICENSE). Refill isn't made by or affiliated with Anthropic or Apple. Claude is a trademark of Anthropic.
