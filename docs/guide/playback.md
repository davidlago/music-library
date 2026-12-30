# Playback

Music Library plays your files as they are: each song at its own sample rate and bit depth, through whatever output
your Mac uses, with a real play queue.

## Bit-perfect output

With **Match output device sample rate to the song** on (Settings ▸ Playback, on by default), the app sets your output
device to each song's own sample rate before it plays: a 44.1 kHz CD rip plays at 44.1, a 24/96 file at 96. When a
device can't do a song's rate, it uses the closest rate that divides evenly (a multiple, then a divisor no lower than CD
rate), so nothing is resampled awkwardly. **Match output bit depth** also sets the device's bit depth to the song's.

- The player bar shows what's happening: "FLAC · 24-bit / 96 kHz → DAC 96 kHz / 24-bit". The output part turns orange
  when the device couldn't match the song ("Output device doesn't support 192 kHz; using 96 kHz").
- The format changes for every app while a song plays, and your device's original format is restored when you quit or
  turn the setting off.
- Devices with a fixed rate (Bluetooth, AirPlay) aren't affected.

Playback uses the output chosen in System Settings ▸ Sound, unless you pick an AirPlay device in the app.

## AirPlay

The AirPlay button, next to the volume in the player and in Now Playing, lists the AirPlay speakers and TVs on your
network: pick one to play there, or the Mac to come back. Only Music Library's music goes to it; other apps keep
playing through the Mac's output. While it plays on AirPlay the player shows "→ AirPlay" after the song's format, and
the Mac's output device is put back to its own format (AirPlay devices run at their own rate).

## The player and Now Playing

The player floats at the bottom of the window, over the pages: the song, a heart for Liked Songs, previous / play-pause /
next, the scrubber, volume, [AirPlay](#airplay), and the queue button. Pages leave room under their last row, so nothing stays hidden behind
it. **Space** plays and pauses (except while typing).

Click the cover to expand **Now Playing**: a large cover, the song's details and credits (click a name for
[Music DNA](music-dna.md)), and whether it was scrobbled to Last.fm. **Esc** closes it.

![Now Playing: the Round Midnight soundtrack's cover large, with the song's genre, label, catalog number, barcode and release details](../screenshots/now-playing.png)

## Samples from Apple Music

On the Mac, a song on a CD, record or album that isn't in your digital collection has a play button of its own. It plays a
30-second sample from Apple Music, with no account or subscription, then goes on to the songs after it (your own files
where you have them). **Play Samples** on a copy's page plays the whole album's, and right-clicking a song offers
**Play Next** and **Add to Queue**.

- The album is looked up on Apple Music, or each song by its title and singer on a compilation, so a sample may be another
  recording of the song. A song Apple Music doesn't have is skipped.
- Samples aren't listens: they don't go to Last.fm or your listening history, can't be liked, and aren't kept in the queue
  when you quit.

## The play queue

The queue works like a streaming app's: the list you started playing from, plus songs you add.

- **Play Next** (in any song, album, artist or playlist menu) puts music right after the current song; songs added with
  Play Next always play next, in order.
- **Add to Queue** adds to the end.
- The queue pane (**View ▸ Show Queue**, ⌥⌘U, or the queue button) shows **Now Playing**, **Next in Queue** and **Next
  From** the album or playlist you started. Drag to reorder, press Delete to remove, **Clear** to empty your additions.

![The queue pane beside an album page: Now Playing and Next From: Round Midnight](../screenshots/queue.png)

The queue and the position in the current song are saved when you quit and restored, paused, the next time.

## Playlists

- **Playlists**: **+** in the sidebar's Playlists header, then add songs from any song menu (**Add to Playlist**). Reorder
  by dragging; Delete removes songs.
- **Smart Playlists**: saved [searches](search.md#smart-playlists) that update themselves.
- **Liked Songs**: every song you've hearted, most recently liked first. Like songs from the player bar, song lists, the
  iPhone, its widget or the Apple Watch.

Playlists can be exported as `.m3u` files (see [Export and backup](export-and-backup.md)) and sync to the iPhone.

## Listening history

Every play is recorded: when, and whether it counted (half the song or four minutes, the same rule as Last.fm). Album
and artist pages show your plays and time listened, and [Insights](insights.md) turns it into a listening report.
Plays on the iPhone come back to the Mac at each sync.

## Last.fm

To scrobble what you play:

1. Create a free [Last.fm API account](https://www.last.fm/api/account/create) (the callback URL can stay empty).
2. Enter the API key and shared secret in **Settings ▸ Last.fm** and click **Connect…**, then allow access in your
   browser.

A song counts once you've listened to half of it or four minutes, whichever comes first (songs under 30 seconds don't
count). **Show what's playing now on my profile** updates your Last.fm "now playing". Scrobbles made offline wait in a
queue (**Waiting to send**) and go out when you're back online.

**Scrobble records I digitize** (off at first) scrobbles each track you save in [Digitize Vinyl](digitizing-vinyl.md#save),
at the time it was recorded, since you heard it then.

### Loved tracks

With **Love liked songs on Last.fm** on (it's on at first, once an account is connected), liking a song loves it on
Last.fm, and unliking it unloves it, on the Mac and on the iPhone. Last.fm knows a song by its artist and title, so
when you've liked two copies of a song (on an album and a compilation, say), unliking one keeps it loved until you
unlike the other. Changes made offline wait in a queue like scrobbles; if you like and then unlike a song before it
went out, only the unlike is sent. Each device sends its own: the iPhone loves what you like on it, and the Mac doesn't
send those again when they come back with a sync or through iCloud. Nothing is sent from the sample library.

Songs you liked before connecting Last.fm (or while the setting was off) aren't sent by themselves. To love them all,
click **Love All Liked Songs…** in **Settings ▸ Last.fm** on the Mac. They go out one at a time, a couple a second.
Nothing is unloved, and songs you loved on Last.fm but haven't liked here stay loved.

### Spin This: CDs and records you play yourself

When you play a CD or record on your own turntable or CD player instead of its digital copy, **Spin This** on its item
page (Mac and iPhone; on the Mac also in the Shelf's and Your Copies' context menus) scrobbles it too. It shows while
Last.fm is connected, for CDs and records with a track list (not in the sample library, and not for a record you're
digitizing: Digitize Vinyl scrobbles that one itself). Pick one of two ways:

- **Playing It Now**: put the needle down and click **Start Spinning** (tap a track first to start somewhere else, or
  **Start Here** on a side). The app can't hear your turntable, so it follows the track lengths: the player bar on the
  Mac and the mini player on the iPhone show **Now Spinning**, with the track playing, Pause (needle up), Next and
  Previous. Each track is scrobbled once it has played half its length or four minutes, and shows on your Last.fm
  profile as you play it. At the end of each side it waits for you: **Flip to Side B** (or **Put On Disc 2**) carries
  on. If it gets out of step, use **Next** when the record moves on (the track playing counts once it played 30
  seconds), **Previous** when the record is behind, or tap the track that's playing in Now Spinning. **Stop** ends it.
  It keeps time while the iPhone app is in the background or closed, and catches up when you open it. Playing music in
  the app ends a spin; on the Mac the space bar pauses and resumes it.
- **Already Listened**: tick what you heard (a side's **All** or **None** in one tap) and when you finished, then
  **Scrobble**. Each track is scrobbled at the time it played, counted back from then by the track lengths (an
  estimate for any track without one). Last.fm takes listens up to two weeks old.

Tracks of 30 seconds or less aren't scrobbled, as with the player. These listens go to Last.fm only: they aren't added
to your plays in the app or to Insights.

When you sync, an iPhone that isn't connected to Last.fm adopts the Mac's account. The iPhone scrobbles what it plays
and loves what you like on it itself, and the Mac doesn't send those plays or likes again.

## Song previews

Songs you don't own play as 30-second Apple Music previews in two places: CDs on [Local Library CDs](local-library.md)
and songs the [Radio DJ](radio-dj.md) mentions. Previews play apart from your queue and never count as plays or
scrobbles.
