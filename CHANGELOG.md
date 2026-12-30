# Changelog

What's new in each release. Add user-visible changes under **Unreleased** as they land; when tagging a release, rename
that heading to the version (for example `## 1.9.0`) and start a new, empty **Unreleased**. The release workflow puts the
section for the tagged version at the top of the GitHub release notes (or **Unreleased**, if there's no section for it).
Releases before 1.8.0 are described on the [Releases page](https://github.com/davidlago/music-library/releases).

## Unreleased

- **Import a collection from Music Collector.** **Physical Collection ▸ Import from Music Collector…** adds the CDs and
  records filed in Collectorz.com's Music Collector for Windows (a `.muc` file) to your Physical Collection, with their
  shelf labels, track lists, barcodes, dates, prices, notes, genres, ratings and songs' chart positions. It lists the kinds of label it finds in the file ("CD", "LP"…)
  and you choose how each is numbered here, so `LP 12` can stay Vinyl #12 while `VA 12` becomes Vinyl #20,012. Covers
  and missing details are then looked up in the background, continuing after a restart. Importing the
  file again only adds what's new and fills in blanks. See
  [Importing from Music Collector](https://github.com/davidlago/music-library/blob/main/docs/guide/physical-collection.md#importing-from-music-collector).
- **Covers from Discogs.** **Change Cover…** now shows Discogs' covers next to the Cover Art Archive's, and **Find Missing
  Covers** on the Shelf looks for all the missing ones at once, taking a cover only when the release's songs match yours.
  Both need your Discogs account. **Show ▸ No Cover** lists what's left (Mac). See
  [Finding missing covers](https://github.com/davidlago/music-library/blob/main/docs/guide/physical-collection.md#finding-missing-covers).
- **Chart positions, and more of your own details.** A CD or record's page shows where its songs charted ("#1 US · #10 UK
  (1965)") and a note for each. Enter them when you add a CD or record (**Add Chart Positions…**), or with **Chart
  Positions…** on its page. **Your Copy** also has your rating (1 to 10), your
  own genres and a full release date. **Update Album Info** on its page looks chart positions up on Wikipedia, fills in
  the missing ones and asks before replacing any of yours, with links to check each one. Find them with `chart:1`, `chart:uk<=10` and `myrating:>=8`. Notes can now be up
  to 100,000 characters.
- **See who sings each song on a compilation you haven't digitized.** The track list of a CD or record names the singer
  under each song when it isn't the album's artist, on the Mac and the iPhone, as it already did for songs you have files of.
- **Listen to CDs and records you haven't digitized.** Every song without a file has a play button for a 30-second sample from
  Apple Music, no subscription needed, and **Play Samples** plays the whole album or adds it to the queue (Mac). See
  [Playback](https://github.com/davidlago/music-library/blob/main/docs/guide/playback.md#samples-from-apple-music).
- **Insights ▸ Charts, a new page about your hits.** Number ones, Top 10s and Top 40s through the years, by artist, album,
  decade and genre, the US against the UK, and every charted song to search and sort. Filter all of it at once by place,
  chart, years, CD or vinyl, genre and artist (Mac). See
  [Charts](https://github.com/davidlago/music-library/blob/main/docs/guide/insights.md#charts).
- **Artist pictures arrive in minutes.** They now come from Deezer first (only when the name matches exactly), instead of
  waiting for MusicBrainz, and Wikipedia's photos still take their place when there are some. Artist and album info
  also keeps going when MusicBrainz turns requests away, where one refusal used to end the whole download.
  **Update All Now** includes artists you only own on CD or vinyl.
- **Music DNA works from every artist's page.** The button was greyed out for artists you only own on CD or vinyl (Mac).

## 1.43.1

- **The app opens again after a spin.** If you'd stopped a **Spin This** (or let it finish) and left it for more than an
  hour, Music Library crashed every time it opened from then on, on the Mac at launch and on the iPhone when it came
  back to the front. A spin left that long is now simply put away, and anything it played that counts is still
  scrobbled. This came with Spin This in 1.41.0.

## 1.43.0

- **Liked songs are loved on Last.fm.** With Last.fm connected, liking a song on the Mac or the iPhone loves it on
  Last.fm, and unliking it unloves it. It's on at first (turn it off with **Love liked songs on Last.fm** in
  **Settings ▸ Last.fm**, on each device). Each device sends its own likes, so nothing goes twice when they sync; changes
  made offline wait and go out later, and liking then unliking a song before it went out sends only the unlike. Songs
  you liked before can all be loved at once with **Love All Liked Songs…** in the Mac's Last.fm settings. Nothing is
  sent from the sample library. See
  [Loved tracks](https://github.com/davidlago/music-library/blob/main/docs/guide/playback.md#loved-tracks).

## 1.42.2

- **Big syncs to Discogs go through.** Syncing 20 or more changes to Discogs could stop for most of a minute and then
  fail. Discogs takes 60 requests a minute, and each copy can need up to three (adding it, then its Media and Sleeve
  Condition). The app now paces every request to Discogs together (the sync, the Shop and edition searches), follows
  what Discogs says is left, and when Discogs turns a request away it waits as long as Discogs asks and sends it again
  instead of failing the copy. While it waits, **Sync to Discogs** says so and counts down to when it carries on, and
  **Stop** works during the wait.

## 1.42.1

- **Searching Discogs works again.** Discogs now refuses everything asked without an account, so searching Discogs in
  Add to Collection or **Change Edition…** failed with "HTTP 401". Those lookups now use the Discogs account you connect
  in **Settings ▸ Discogs** (the personal access token Sync to Discogs and the Shop already use): the edition search,
  **Discogs' Runouts…**, the track lists of copies found on Discogs, and the Shop's Discogs summary of an edition.
  Without an account the search says to connect one, with a button that opens Settings, and runs again once you have.
  See
  [Adding to your collection](https://github.com/davidlago/music-library/blob/main/docs/guide/physical-collection.md#adding-to-your-collection).
- A copy's value is no longer replaced by "nothing on Discogs" when Discogs refuses to answer (no account connected, or
  a token it no longer accepts), on the Mac and the iPhone: the page says why and keeps the value it had, and
  **Update Values** stops and says why instead of going through every copy.
- The Shop, the price guide and the Radio DJ say when Discogs needs an account instead of "nothing on Discogs matches".

## 1.42.0

- **Import Files…** on a CD's page (and **Import a Transfer…** on a record's) now matches the files to the copy's tracks
  in a sheet of its own, instead of sending them to the Import page to be looked up one by one. Made for files ripped
  or transferred elsewhere and named only by number, like an external CD ripper's `TRK1.WAV`, `TRK2.WAV`…: they're
  matched in order, lined up by length, flagged when a length doesn't agree, and imported tagged as their tracks, with
  WAV and AIFF saved as FLAC. See
  [Files for a CD or record you own](https://github.com/davidlago/music-library/blob/main/docs/guide/importing.md#files-for-a-cd-or-record-you-own).
- The Import page's bars and its Import button no longer sit under the player.

## 1.41.0

- **Spin This**: scrobble a CD or record you play on your own turntable or CD player, on the Mac and the iPhone. From
  its item page, either put it on now and Music Library follows along by the track lengths (Now Spinning in the player
  bar, each track scrobbled as it plays and shown as Now Playing on Last.fm, waiting for you to flip at the end of each
  side), or tick what you already listened to and when you finished. See
  [Spin This](https://github.com/davidlago/music-library/blob/main/docs/guide/playback.md#spin-this-cds-and-records-you-play-yourself).

## 1.40.0

- **Open in Apple Music** on album pages and on the pages of your CDs, records and downloads, on the Mac and the
  iPhone: the album in the Music app, ready to play, for a CD you haven't ripped or a record you haven't digitized yet,
  or to hear Apple's own (sometimes higher-resolution) master. Found through MusicBrainz's Apple Music link, a barcode,
  or the artist and title; when Apple Music doesn't seem to have it, **Search Apple Music** looks for it there. See
  [Apple Music](https://github.com/davidlago/music-library/blob/main/docs/guide/albums-and-artists.md#apple-music).

## 1.39.0

- Records you digitize can be scrobbled: turn on **Scrobble records I digitize** in Settings ▸ Last.fm, and each track
  you save in Digitize Vinyl is scrobbled at the time it was recorded, since you heard it as it recorded. See
  [Digitizing vinyl](https://github.com/davidlago/music-library/blob/main/docs/guide/digitizing-vinyl.md#save).

## 1.38.0

- A new look on the Mac and the iPhone, borrowed from a record shop at night: in dark mode, warm ink pages, cream type
  and a brass accent; album, artist and copy pages lead with the title in heavy condensed capitals under a tracked-out
  line (Album · 1959), the artist in italic serif, and Play as a brass capsule; sections open with a short brass bar;
  genres are coloured tags; album notes and biographies are set in a serif. Light mode is the same shop by day: cream
  paper, ink type and a deeper brass. The sidebar opens with the app's name, and its selection is a quiet grey.
  Figures in Insights, the Listening report and the Buy List are set in the same condensed type, empty pages lead with
  a brass symbol and a poster title, list and settings sections have brass headings, Music DNA's people are purple,
  teal and orange, and the iPhone's widgets and the Apple Watch app wear the same colours and type.

## 1.37.0

- New to the Mac app? **File ▸ Explore a Sample Library** (also on Listen Now while your library is empty) opens a
  library of fictional artists, CDs and records to try everything with, as on the iPhone; **Use My Own Library** goes
  back. It's never synced to your iPhone or backed up. An empty library now opens on Listen Now, with Import, Add to
  Physical Collection and the sample. See
  [Getting started](https://github.com/davidlago/music-library/blob/main/docs/guide/getting-started.md#try-it-with-the-sample-library).
- The iCloud build of the Mac app keeps your keys and passwords in the keychain that belongs to the app itself, so
  later versions (and a copy from the Mac App Store) read them without asking. macOS asks one last time, when this
  version first reads them.
- Getting the Mac app ready for the Mac App Store: a sandboxed build that asks once per inserted CD for permission to
  read it and remembers a library folder outside `~/Music` you choose. The download from GitHub stays as it is, and
  leaves its settings in your library folder (`.MusicLibrary-settings.plist`) so the App Store version on the same
  Mac starts with them: your paired iPhones, your iCloud backup and the rest carry on as before.

## 1.36.2

- The Mac's Shop now searches [Discogs](https://www.discogs.com) first, whose database lists far more CD and vinyl
  editions than MusicBrainz, especially records and new, local or rare releases; MusicBrainz is searched only when
  Discogs has nothing. Editions found on Discogs take their release or master straight to the Discogs listings and the
  price guide, and show covers when your Discogs account is connected.
- Shopping for an album from the Buy List or Recent Finds now reads its Discogs listings, from the album's Discogs
  master, instead of skipping Discogs.

## 1.36.1

- Removing a song no longer loses its plays: when you add the same song to the same album again (rip the CD again,
  digitize the record again, or add the download again), it gets back its play count, listening history and like.
  Songs removed before this version can't get theirs back, since their plays were deleted then.

## 1.36.0

- A copy's **Runouts** are now one field per side: **Side A**, **Side B** (and **C**, **D**… for a set of several
  records) for a record, one per disc for a CD. Discogs' runouts each have a **Use for** button that copies that one to
  the side you pick (the side Discogs names is offered first); every side stays editable. Runouts typed in 1.35 aren't
  carried over: type them again, or pick them from Discogs.

## 1.35.1

- Fixed: on the Mac, **Open in Apple Music** in the Shop (and **Open Song in Apple Music** on a song) opened the Music
  app but then crashed Music Library.

## 1.35.0

- Record a CD's or record's pressing and condition: **Runouts** (the matrix/runout codes in the dead wax or around a
  CD's centre ring) and a **Condition** grade for the record or disc and for the sleeve or case (Mint down to Poor, on
  the Goldmine scale Discogs uses), on the copy's page and in Add to Collection. See
  [Physical Collection](https://github.com/davidlago/music-library/blob/main/docs/guide/physical-collection.md#pressing-and-condition).
- A **Grading Guide** (the ? next to the grades on the Mac, and on a copy's page on the iPhone) explains each grade
  for a record, a CD and a sleeve or case, with drawings of the wear to look for. On the Mac, click a grade in it to
  choose it.
- Picking an edition from Discogs (Add to Collection, Change Edition…) shows its runouts, barcodes and pressing plant,
  so you can tell which pressing you have; **Use Runouts** copies them into your copy.
- What a copy is worth now comes from Discogs alone: its own pressing (or the album's most common one), at Discogs'
  suggested price for its grade, or Very Good to Near Mint when it isn't graded; without suggested prices, the low to
  high of what that pressing has sold for on Discogs (valued at the median), else its cheapest copy for sale. eBay is
  no longer used for it, and copies priced from eBay are priced again.
- The Shop's price at the top is now Discogs' suggested price (Very Good to Near Mint) for the album's most common
  pressing, plus what US sellers typically charge to ship it (on the Mac, from the Discogs listings the Shop reads),
  rather than eBay's sales.
- Sync to Discogs writes your grades into your Discogs collection's Media Condition and Sleeve Condition. It only sets
  grades you've entered here, and never clears one.
- Search your collection by `runout:` and `grade:` (`grade:vg+`, `grade:>=vg+`, `grade:none`).

## 1.34.0

- New: a **Buy List** for the albums you're looking for, on the Mac (Acquire ▸ Buy List) and the iPhone (Collection tab
  and Shop tab). Add an album from the Shop after looking it up or scanning its barcode, from a Local Library CD, or by
  name; each one keeps what it goes for (the cheapest copy on Discogs or eBay, the fair price, and how that moved since
  the last check), with the most you'd pay so you can see what's a deal. **Refresh Prices** checks them all again. The
  list syncs between the Mac and the iPhone, changes on either side included.
  [Buy List](https://github.com/davidlago/music-library/blob/main/docs/guide/shop.md#buy-list)
- New: what your CDs and records are worth. An item's page shows **What It's Worth**: its edition's fair price on
  Discogs and eBay against what you paid, the cheapest copy for sale, and the full price guide. The **Owned** pane of
  Insights adds **Collection Value** (the total, what it's gained over what you paid, the most valuable copies and the
  biggest gains; **Update Values** on the Mac prices every copy) and your Buy List.
  [What it's worth](https://github.com/davidlago/music-library/blob/main/docs/guide/physical-collection.md#what-its-worth)
- New: the Shop shows the album's **track list** from Apple Music, on the Mac and the iPhone: click or tap a song for
  its 30-second preview (or **Play Previews** for all of them in a row), and **Open in Apple Music** opens the album in
  the Music app, ready to play with your subscription. [Track list](https://github.com/davidlago/music-library/blob/main/docs/guide/shop.md#track-list-and-apple-music)
- New: **Recent Finds** sync between the Mac and the iPhone (Wi-Fi sync and iCloud), and the Mac's Shop shows them
  too. The finds already on your iPhone go to the Mac at the next sync. [Recent Finds](https://github.com/davidlago/music-library/blob/main/docs/guide/shop.md#recent-finds)
- Removed: the local library list (**List for Music Library**, and its page in the sidebar). Local Library CDs now have
  **Add to Buy List** instead, and `is:onlist` finds the CDs on your Buy List.

## 1.33.0

- New: the Shop has a price guide, on the Mac and the iPhone: a fair price to lead with, Discogs' figures for the edition,
  the most collected one and the original (with suggested prices by condition and the versions in your Discogs collection
  when Discogs is connected), and what copies are listed for on eBay. Sign in to eBay in **Settings ▸ Shop** (optional; on
  eBay's own page, the app never sees your password) to add what copies recently sold for.
  [Shop](https://github.com/davidlago/music-library/blob/main/docs/guide/shop.md#price-guide)
- New: a **Shop** tab on the iPhone, for record stores and fairs: look a CD or record up by name or by scanning its
  barcode, and see its price guide, whether you already have it and where to buy it, with your recent finds kept.
  Your Mac hands over its Discogs account when you sync.
  [Shop on iPhone](https://github.com/davidlago/music-library/blob/main/docs/guide/shop.md#on-iphone)
- New: with the Radio DJ on, the Shop has an AI crate-digging friend, a bargain-hunting audiophile collector: snap a
  record in a store and it works out which one it is (offering likely albums to tap, or asking for a photo of the back
  when it can't tell), prices it, checks your collection and tells you whether it's worth taking home. On the Mac, **Ask**
  next to the album you're shopping for. The Radio DJ can also look up the price guide anywhere.
  [Your crate-digging friend](https://github.com/davidlago/music-library/blob/main/docs/guide/shop.md#your-crate-digging-friend)
- Changed: the Mac and the iPhone now draw CDs, records, label stickers and badges with the same code, so they look
  alike: on the Mac, the number of copies you own shows on the case or sleeve itself (as on the iPhone), and on the
  iPhone, record sleeves get the Mac's cardboard finish and a download album with only some songs bought says so.
- Changed: Insights, Music DNA, the Radio DJ's conversation and the artwork tint behind pages are now drawn by the
  same code on the Mac and the iPhone, so the two apps show the same cards with the same wording. On the Mac, New to You
  is one card, the Owned pane's shelves show the next label with a button to add a copy, the find field lists matching
  items as you type, and spending has a Running Total view. On the iPhone, the Listening banner names your top artist,
  the Owned pane groups Artists and Genres / Release Eras / Record Labels under pickers, and artist pages are tinted by
  the artist's photo all the way down, like album pages.

## 1.32.1

- Fixed: on the Mac, 48, 96 and 192 kHz songs put Bluetooth earbuds into their 16 kHz mono call mode. They now play at
  the earbuds' music rate (44.1 kHz on most).
- Fixed: when the iPhone couldn't use iCloud, it always said to sign in, even when it was signed in. It now says what's
  wrong: not signed in, iCloud Drive turned off for the app (with where to turn it on), or a build of the app made
  without iCloud. While it can't reach iCloud, plays and likes stay on the phone until it can.

## 1.32.0

- New: **AirPlay** on the Mac and the iPhone. The AirPlay button (next to the volume in the Mac's player and in Now
  Playing, and under the controls in the iPhone's Now Playing) sends the music to AirPlay speakers and TVs; on the
  iPhone you can pick several at once. The Mac sends only Music Library there, so other apps keep the Mac's output. On
  AirPlay the output's sample rate is left alone, and on the iPhone every song plays without gaps.
  [Guide](https://github.com/davidlago/music-library/blob/main/docs/guide/playback.md#airplay)
- Fixed: on the iPhone, songs start right away instead of after a pause that grew with the file's size (about 8
  seconds for a 26-minute 24/192 FLAC, a second or two for most hi-res songs). The first time you skip around in a song
  started that way, it takes that moment instead.
- Fixed: the iPhone's reminder to turn its volume all the way up for bit-perfect output now also shows for USB-C DACs
  that iOS lists as headphones, like the HiBy FC4.

## 1.31.0

- New: **offload music from the Mac to iCloud.** With your music backed up to iCloud, **Offload from This Mac** (in the
  menus of albums, artists, playlists and songs) frees its space on the Mac while it stays in your library, and
  **Settings ▸ iCloud ▸ Offload music not played in** does it for albums you haven't played in a while (with **Keep on
  This Mac** for the exceptions and **Offload Now…**). Playing an offloaded song downloads it first; **Download to This
  Mac** brings it back for good. A struck-through cloud on an album's, CD's or record's cover (and next to a song)
  shows what's in iCloud only. Offloaded songs stay in the backup whatever it's set to, and the iPhone gets them
  straight from iCloud. Before going back to an older version, bring them back with **Settings ▸ iCloud ▸ Download
  All to This Mac**: older versions would let them go from iCloud. [Guide](https://github.com/davidlago/music-library/blob/main/docs/guide/icloud.md#offload-music-from-the-mac)
- New: **Set Up from iCloud** on a new Mac moves your library there from the iCloud backup, with the music downloading
  as you play it; the old Mac stops backing up and says so.
  [Guide](https://github.com/davidlago/music-library/blob/main/docs/guide/icloud.md#a-new-mac)
- New: a new iPhone says it's looking for your library in iCloud while it arrives, instead of showing an empty screen.
- Changed: clicking the section already selected in the Mac's sidebar goes back to its main page (the album list from
  an album, say).
- Fixed: the Mac window can be dragged from anywhere along its title bar, not only from its top edge.

## 1.30.1

- Changed: switching the iCloud backup from **Everything** to **Library, covers and chosen music** starts the list with
  your **Entire Digital Collection**, so nothing already in iCloud is let go until you take it out with **Remove from
  iCloud**.
- New: **Delete Now…** next to **Waiting to be deleted** (in **Settings ▸ iCloud** and on the iCloud page) deletes the
  music the backup no longer holds from iCloud right away, instead of after 30 days, to free that space.
  [Guide](https://github.com/davidlago/music-library/blob/main/docs/guide/icloud.md#whats-kept)

## 1.30.0

- New: **iCloud backup.** **Settings ▸ iCloud** on the Mac backs up your library to your own iCloud: the library
  database (songs, plays, likes, playlists and your physical collection), covers and artist photos, and, if you choose,
  the music too, either **chosen music** (**Add to iCloud** in album, artist, playlist and song menus, listed on the new
  **iCloud** page under Devices) or **Everything**. It runs by itself after changes and on **Back Up Now**, keeps earlier
  copies of the database (the last 10, one a day for two weeks, one a week for two months), keeps music you take out for
  30 days, and doesn't take extra space on the Mac.
  [Guide](https://github.com/davidlago/music-library/blob/main/docs/guide/icloud.md)
- New: **File ▸ Restore from iCloud…** restores the library as it was on any of those days into a new folder, with the
  music the backup holds, or just its database into the open library (keeping the one from before).
  [Guide](https://github.com/davidlago/music-library/blob/main/docs/guide/icloud.md#restore)
- New: on the iPhone, **Settings ▸ iCloud ▸ Use iCloud** keeps the library, covers and photos up to date from your Mac's
  iCloud backup without the Mac nearby (a phone with no library gets one without pairing), and **Download** gets songs
  from the backup when the Mac isn't on the same Wi-Fi. Your plays, likes and Download / Remove requests reach the Mac
  through iCloud too, within a minute while Music Library is open.
  [Guide](https://github.com/davidlago/music-library/blob/main/docs/guide/icloud.md#on-the-iphone)
- Changed: the Mac app has a new bundle identifier (`io.github.davidlago.MusicLibrary`), which iCloud needs. Your library
  and settings carry over by themselves the first time it opens, but macOS asks once more to allow keychain access,
  local network access and (for Digitize Vinyl) the microphone, and you'll need to sign in to your public library's
  catalog again.

## 1.29.0

- New: **Sync to Discogs…** (Physical Collection menu, and the top of the Shelf) adds your CDs and records to your
  collection on [Discogs](https://www.discogs.com) with a personal access token (**Settings ▸ Discogs**). It goes one
  way and shows what it will do first: additions are ticked, copies only on Discogs are listed for removal but left
  unticked, and copies already there are matched instead of added twice. Each CD or record is found from the edition
  you picked, its MusicBrainz release, or a search by barcode, catalog number, country and year; one found by album
  only is marked **Closest edition** so you can check the pressing.
  [Guide](https://github.com/davidlago/music-library/blob/main/docs/guide/physical-collection.md#sync-to-discogs)

## 1.28.0

- New: **Add to Physical Collection** and **Change Edition…** can search [Discogs](https://www.discogs.com) as well as
  MusicBrainz (**Search: MusicBrainz | Discogs**), by barcode, words, catalog number or a pasted Discogs release link,
  for the records and CDs MusicBrainz doesn't list. The copy keeps its Discogs release: its cover, barcode and details
  come from it, and its page and Digitize Vinyl take the track list from it, with the record's sides. Adding a copy
  downloads its album info and track list right away.
- New: **Listen Now**, the first row of the Mac sidebar and the page the app opens on. It leads with the album playing
  (or the one you played last), with Play, Shuffle and Open Album, then the albums you've been playing, your week in four
  numbers, what's up next, and the album's neighbors on the shelf.
- Changed: the Mac sidebar has four sections instead of seven: **Collection** (Shelf, CDs, Vinyl, To Digitize, Albums,
  Songs, Downloads), **Explore**, **Acquire** (Import, ripping, Digitize Vinyl, your public library and the Shop) and
  **Devices** (iPhone, Export List), with your playlists below.
- Changed: the Mac player floats at the bottom of the window as a glass capsule over the pages, which leave room under
  their last row for it.
- Changed: the iPhone app has four tabs: **Listen Now** (where it opens: the album playing or played last, tinted by its
  cover, with what you've been playing, its neighbors on the shelf, your week and what's up next), **Collection** (your
  CDs and records, then your digital collection), **Explore** (Artists, Music DNA and Insights) and **Search**. **Sync**
  and **Settings** are buttons at the top of Listen Now.
- Changed: artist pages on the Mac take their color from the artist's photo, like album pages from their cover, and the
  tint is stronger on both devices.
- Changed: **themes are gone**. Music Library now has one look in **Light** and **Dark**, following your Mac or iPhone,
  with **System**, **Light** or **Dark** in **Settings ▸ Appearance** on the Mac (also **View ▸ Appearance**) and under
  **Appearance** in the iPhone app's Settings. A theme you had picked becomes its mode: themes that came in light and
  dark follow the system, the others stay light or dark.

## 1.27.0

- New: choose the **Radio DJ**'s model. Add a Claude API key, an [OpenRouter](https://openrouter.ai) key, or both, in
  Settings ▸ Radio DJ on the Mac, then **Choose Model…** to pick one of the Claude models (Claude Opus 5.5 stays the
  default) or any OpenRouter model that can use tools, each with its price per million tokens, its context window and
  whether it sees photos. The choice and keys go to your iPhone at the next sync. With OpenRouter, spending shows what
  OpenRouter says each reply cost. [Radio DJ](https://github.com/davidlago/music-library/blob/main/docs/guide/radio-dj.md#choose-the-model)

## 1.26.0

- New: show the **Radio DJ** a photo. On iPhone, tap the camera button in the DJ's sheet to take a picture of a record
  or CD (touch and hold for your photo library); on the Mac, choose, paste or drop images on the DJ's panel. The DJ
  reads the cover, spine, back or label to tell you what it is and which edition, whether you already have it and what
  else by the artist you own, what the reviews say, and what a fair price is. Photos are sent without their location.
  See [Show it a photo](https://github.com/davidlago/music-library/blob/main/docs/guide/radio-dj.md#show-it-a-photo).

## 1.25.1

- Fixed: the Radio DJ could link an album you don't own to the Wikipedia article of a different album with the same
  name (Lisa Stansfield's *Affection* opened Koda Kumi's). Without knowing the artist it now links only when a single
  album has that name, and the DJ names the artist more often.

## 1.25.0

- New: **Shop for CDs** is now **Shop**, for CDs and vinyl. Pick **CD** or **Vinyl** next to the search fields to find
  an album's record editions on MusicBrainz (12", 7", 2×LP…) and compare copies for sale on Discogs, eBay (Records),
  CDandLP and Alibris, with shipping and a total in dollars. Album pages add **Shop for It on Vinyl** to their … menu,
  and records in your collection have **Shop for This Record**.
  [Guide](https://github.com/davidlago/music-library/blob/main/docs/guide/shop.md)
- New: ask the **Radio DJ** to help you find an album to buy ("can you find me this on vinyl?") and, on the Mac, it
  opens the Shop searching for it, then tells you what came up and which edition to pick. You choose the edition and
  the copy; it never buys anything.
- Fixed: the Radio DJ greeted you as a night owl in the middle of the afternoon. It now knows your local time.
- Changed: putting the **Radio DJ** on the air is now free. The DJ says hello for the time of day and offers a few
  questions to start with; the first, **Tell me about …**, gives the same opening segment as before. Nothing is sent to
  Claude until you pick one or ask your own.
- Changed: links in the DJ's words to artists, albums and songs you don't own are light red instead of purple.
- Fixed: in the DJ's words, the icons beside links (the headphones of an Apple Music preview, the play button of a
  song you own, the arrow of a web page) are clickable too, not only the words (on the Mac, from macOS 15).
- Changed: while digitizing a record, the playhead follows the recording, so **Split at Playhead** starts a new track
  right then (clicking the waveform doesn't move the playhead until you stop or pause). After recording, splitting
  works as before.
- Fixed: clicking the vinyl waveform sometimes put the playhead a little off from where you clicked (a click that
  moved a point or two scrolled the view first).

## 1.24.0

- Fixed: refreshing a downloaded library catalog (Local Library CDs) while the library's website was struggling could
  forget most of its CDs: a page that came back empty or short ended the scan as if it were complete, and every title
  not yet read was dropped. Such a page is now read again after a pause (or the refresh stops and resumes later), and
  titles are only dropped after a scan that really read the whole catalog.
- New: a **Radio DJ** who tells you about the album or artist you're looking at. Add a Claude API key in Settings ▸
  Radio DJ on the Mac, then press **On Air** in the toolbar of an album, artist or collection item page (on iPhone, the
  radio button at the top of the page). The DJ opens with the story behind the music, the people who made it and how it
  connects to other records, then answers your questions, checking facts on the web as it talks and showing its
  sources. It can also look through your own collection to answer things like "what else do I have by them, most
  played first?" or "which of these do I own on vinyl?" (the search runs on your device; only the matching rows are
  sent). Name your DJ in Settings; it picks the Claude model itself. It's off until you summon it, then stays on the air
  while you browse (beside the pages on the Mac; on iPhone, swipe it away and tap the radio button, red while
  the DJ is on, to bring it back): go to another album or artist and tap "Tell me about…", or just ask. The whole feature stays hidden without a
  key.
- Artists and albums the DJ mentions that you own are links to their pages, and songs you own get a play button that
  plays them in their album (on iPhone, songs that are on the phone; others link to their album). Songs you don't own
  get a headphones button that plays a 30-second Apple Music preview, and artists and albums you don't own link to their
  Wikipedia article, checked first (through disambiguation pages when needed; no link when there's no article about
  them); those links are purple, yours are in the accent color.
- The DJ's button is on every page (in the window's toolbar on the Mac, at the top of every page on iPhone), and the DJ knows
  where you are: the album or artist, the Shelf, Insights, a playlist, your search. It can answer questions about your
  numbers too ("how many minutes of Roy Orbison do I own?", "what did I play most this month?") from the same stats
  as Insights. Tell the DJ your name in
  Settings ▸ Radio DJ and it'll greet you by it now and then.
- Fixed: the first sync after opening the Mac app could time out, and work when you tried again. macOS sometimes
  refuses the app's first local network connection; the Mac now tries again with a new one right away, and says so
  if macOS keeps blocking it.
- The key, the DJ's name and yours go to the iPhone app when you sync (remove the key on the Mac to turn the DJ off on both).
  Settings shows what the DJ has cost this month and in all, estimated at Claude API list prices, on the Mac and on
  each iPhone.
- **Documentation**: a user guide that explains every feature, how it works and how to set it up, in a new
  [Docs](https://davidlago.github.io/music-library/docs/) section of the website (and in
  [docs/guide](https://github.com/davidlago/music-library/tree/main/docs/guide) on GitHub). The README and the website
  are shorter and up to date, with new screenshots throughout.

## 1.23.2

- On the Mac, the app no longer crashes on macOS 27 when it opens with the queue showing, or when you show the queue.
  The queue is now a fixed-width pane at the right of the window.

## 1.23.1

- On the Mac, seeking in a FLAC file (by dragging the scrubber, or by resuming a song where you left off) now lands
  where the clock says. Before, songs such as digitized records could play on past their length.
- **Digitize Vinyl** no longer cuts a recording into tracks for you. **Detect Tracks** is gone, along with the cuts it
  made when you stopped recording: it could split a long track at a soft passage. You make the cuts yourself with
  **Split at Playhead** and by dragging their edges, also while you record: click the waveform where a song starts and
  split there (the last track grows with the recording), and pick each track's song as you go.

## 1.23.0

- **Digitize your records.** A new **Digitize Vinyl** page under Import records a record you own (add it to your
  Physical Collection first; the page points you there) from the input you choose, at the sample rate and bit depth
  you choose (up to 24-bit / 192 kHz), with a level meter. **Listen** plays the input through your speakers or
  headphones while you check levels or record, without changing what's recorded. Record continuously, pausing to turn
  the record over, then cut the recording into tracks on its waveform: **Detect Tracks** finds the songs from the gaps
  and names them from the record's MusicBrainz track list, and you can listen from any point, drag a track's start and
  end, split and delete. **Save** adds them to your digital collection as lossless FLAC, tagged and filed like a ripped
  CD, and marks the record digitized. You can save a few tracks at a time; the recording is kept, even after quitting,
  until you discard it. A record's page has **Digitize…** (or **Digitize the Rest…**), and its … menu and the Shelf's
  context menu have **Digitize This Record…**. The first recording asks for permission to use the microphone (the
  input).
- **The iPhone app now runs on iOS 26**, not only iOS 27.

## 1.22.0

- **CDs MusicBrainz doesn't know can be ripped as you name them.** When macOS has names for a disc (the ones Finder
  shows, from its CD-Text or Gracenote), its page lists the song titles instead of "Track 1, Track 2…" and fills in
  the album and artist (a disc named "Placido Domingo Popular Favorites" becomes Popular Favorites by Plácido Domingo,
  using the artists in your collections or MusicBrainz). Fix any of them on the page (click a song title to change
  it), pick a cover with **Choose Cover…** (covers found on the Cover Art Archive, a file, the clipboard, or an image
  dropped on it, also from a web page), and **Rip** puts the songs straight into your digital collection with those
  names and that cover. The disc can also go in your physical collection: its page asks whether it's yours, with its
  label, purchase date and price, and **Catalog Without Ripping** works. **Rip to Import Queue** is still there, and
  now names and tags each file with its title.
- **A new look for Listening in Insights**, on the Mac and the iPhone, inspired by Last.fm's listening reports. A
  banner shows the period's plays over a blurred photo of your top artist, with each day's plays next to the same span
  before and how much more or less you listened. **Top Charts** puts your #1 artist, album and song up big with their
  photo or cover (each panel takes its color from the picture), followed by the next four, ranked by plays or time.
  **New to You** shows how many of the artists, albums and songs you played were new, with the top one of each. A
  **Listening Clock** dial shows your busiest hour and day, **Music by Decade** your favorite decade's top album, and
  **Quick Facts** compare listening time, plays a day, your most active day and days with music with the span
  before. Artists and albums open their pages.

## 1.21.0

- **Clearer names: Digital Collection, Physical Collection and Local Library.** What used to be "Library" is now your
  **Digital Collection**: your music files (Songs and Albums), including the albums you bought as downloads.
  Your **Physical Collection** is the CDs and records you own: **Shelf**, **CDs**, **Vinyl** and **To Digitize**.
  **Downloads** moved to the digital side (the Mac sidebar's Digital Collection section and the iPhone's Digital tab),
  and the Shelf now holds only CDs and records; downloads still show in Your Copies on album pages and in the spending
  of Insights. The public library catalog is now **Local Library CDs**, in the sidebar's **Local Library** section and
  **Settings ▸ Local Library**. In Insights, the panes are **Owned** (CDs, records and downloads), **Digital
  Collection** and **Listening**. On the iPhone, the tabs are **Physical** and **Digital** (with Insights, Sync and
  Search).
- **Explore: Artists from both collections.** On the Mac, **Artists** moved to the sidebar's **Explore** section, with
  **Insights**, **Music DNA** and **Concerts**, and now lists the artists of both collections: someone you only own on
  CD or vinyl is there too ("2 albums you own"), and their page shows what's in your physical collection. On the
  iPhone, **Insights** opens with an **Explore** section: **Artists** (everyone in both collections) and **Music DNA**.
- **Music DNA across both collections.** CDs and records with no digital copy add their songs to Music DNA from their
  MusicBrainz credits (now kept with each album's info), so a player you only have on vinyl links to the same people
  as your music files; their songs are listed by the copy they're on.
- **Covers reach the digital album.** A new cover for a CD or record whose music is in your digital collection can go
  to that album too (its `cover.jpg` and, optionally, the art embedded in its files, as on the album page), and a cover
  changed on an album page reaches the copies its songs came from.
- **Your Physical Collection: CDs and vinyl.** Music Library now catalogs every CD and record you own, whether or not
  it's in your digital collection: CDs you've ripped and ones you haven't, and records (usually never digitized), plus
  the albums you bought as downloads. A new **Physical Collection** section at the top of the Mac sidebar (**Shelf**,
  **CDs**, **Vinyl** and **To Digitize**) shows them as jewel cases and record sleeves or as a list, sorted by label,
  artist, title, year, purchase or date added, and the app opens there once you own a CD or record; downloads are
  under **Downloads** in the Digital Collection section. Each item has its own page: the edition, your copy's details
  (edited in place), its digital copy (ripped, partly ripped, not ripped yet, from another copy or no longer in your
  digital collection, with **Rip Now**, **Import a Transfer…** or **Link Digital Copy…**), the track list (a record's
  with its sides), other copies of the album, and **Previous/Next on Shelf** (⌘[ and ⌘]). See [Your physical
  collection](https://davidlago.github.io/music-library/docs/physical-collection.html).
- **Label numbers per medium.** CDs and vinyl each have their own label series, both starting at 1: the number is on a
  white strip across the top of the jewel case's hinge or down the same edge of the record's sleeve, showing just the
  number: the case or sleeve under it tells CD #12 from Vinyl #12, and labels in text are always written with their
  series. Hover a cover's sticker or badge on the Mac, or press and hold it on the iPhone, for what it means. The
  next number is suggested, a number already used in the same series is refused (with the next and the first free
  numbers offered), and **Label Check** lists free numbers and duplicates.
- **Find by Label** (⌘L on the Mac, the Physical tab on the iPhone, the Physical page on the Apple Watch, and Siri:
  "Find CD 12 in Music Library") tells you what's at a label and what sits on either side of it on the shelf. The
  watch finds labels even away from the iPhone, and gets its index of your labels as soon as you open it with the
  iPhone nearby (a large collection's still comes as a file transfer, which can take longer), so Find works right
  away.
- **Adding to your physical collection.** **Add to Physical Collection…** (⇧⌘N) finds the edition on MusicBrainz by
  the barcode on the case (a USB barcode scanner works), a few words of the album and artist, or the catalog number,
  for a CD, a record or a download, with **Add & Next** for a stack of them; anything MusicBrainz doesn't list can be
  entered by hand. Albums in your digital collection can be added from their page (**Your Copies ▸ Add a Copy**), the
  Albums grid, or in bulk with **Physical Collection ▸ Add Albums You Own…**.
- **Unripped CDs and Catalog Without Ripping.** Inserting a CD says which item in your physical collection it is, or
  adds it with the next label (Settings ▸ Physical Collection can make it ask instead); the rip is linked to it when
  its first track is imported. **Catalog Without Ripping** adds the CD with its cover and ejects it. The Import page
  can mark files as the digital copy of a record (a needle-drop) or CD, and save songs you bought as one album
  download. Removing an album from your digital collection keeps its items, with their covers, marked not ripped.
- **Search what you own.** New search keys: `own:` (cd, vinyl, download, physical, any, none), `ripped:` (yes, no,
  partial, missing, other), `sticker:` (label numbers, like `sticker:cd100-199`), `bought:`, `paid:`, `copies:`,
  `barcode:` and `catno:`, plus `#12`, `cd#12` and `vinyl#12` in search boxes. Typing a label shows the item above the
  results, and a **What You Own** strip lists the matching items. In Local Library CDs, `own:` means you own it (on
  CD, vinyl or as a download), while `is:owned` keeps meaning in your digital collection.
- **The Owned pane in Insights** (on the Mac and the iPhone) now covers everything you own: how much is digitized,
  your label series with free numbers and duplicates, how you own your music by medium, spending by medium over time,
  cost per play and per hour, best value, what's still in the wrapper, artists, genres, decades, and record labels and
  countries.
- **Your Copies on album pages.** Album pages list every copy you own, with what the album has cost you per play, and
  their covers show the CD's case, the record's sleeve or the download badge. The Albums grid's Owned switch is now a
  **Owned** menu (All Albums, Albums You Own, Albums You Don't Own). Local Library CDs and Shop for CDs say when a CD
  is already in your physical collection ("In your physical collection: CD #142") and have **I Own This**.
- **The physical collection on the iPhone.** A new first tab, **Physical**, has Find by Label, your CDs, vinyl and
  what's left to digitize, item pages, and **Ready to Download** (with **Download All**) for digitized items whose
  songs aren't on the phone; your downloads are in the **Digital** tab. Items with no digital copy aren't dimmed and
  have no Download button. Everything you own and its covers always go to the phone, read-only (it's edited on the
  Mac), and the Mac's iPhone page has **Owned Music on iPhone**, per phone, to also put the digital copies of your
  CDs, your records or everything you own that's digitized on it.
- **The Physical Collection widget** (Recent Purchases before; widgets you placed keep working) shows the latest CD or
  record you added in its case or sleeve, how many CDs and records you have and how many CDs are left to rip, and your
  next labels, also on the lock screen and the watch face. The watch's **Physical** page replaces Purchases, with
  your counts ("34 CDs · 5 records"), what you added lately and Find.
- **"Record label"** is now the name of the company everywhere ("Label" was confusing next to label numbers); the
  `label:` search key keeps its meaning.
- **Upgrading keeps everything you filed.** The first time this version opens your library, every album you'd marked
  as owned becomes an item you own with its label number, purchase date and price (a CD on the Shelf, or a download),
  and albums you bought songs from show as downloads. Nothing in the library is removed or changed, and libraries made
  by every version since 1.14 are tested to migrate this way.
- **Albums marked as owned before 1.19 read as CDs.** Those versions didn't record whether you owned the CD or a
  download, so they come over as CDs; if one was a download, change its medium on the item's page.
- **iPhones with an older version** (1.14–1.20) keep showing the CDs and downloads of the albums in your digital
  collection (with CD labels from 1.18), but not your records, items with no music in your digital collection, or
  second copies; smart playlists that use the new search keys show empty there (or unfiltered, with a negated key like
  `-own:vinyl`). Update the iPhone app to see everything you own.
- **Going back to an older Mac version.** If you open the library with an older version after this one, what you
  change there to CDs and downloads is picked up when you open it with this version again, but deleting an album's
  copy there has to be done again here. That version doesn't see the label number of a second CD of the same album, so
  it can suggest or accept a number that's taken: **Label Check** finds the duplicate after updating again. An older
  Mac syncing a phone removes the items' own covers from it until the next sync from this version.

## 1.20.0

- **Shop for CDs.** A new **Shop for CDs** page in the sidebar finds the exact CD on MusicBrainz, by a few words of the album
  and artist, by an artist alone (to browse their albums), or by the barcode or catalog number on the case, and lists
  its CD editions (year, country, label, catalog number,
  barcode). Pick one, or any CD edition of the album, and the app gathers new and used copies that ship to the US from
  Discogs, eBay, CDandLP and Alibris: price, shipping, condition, seller and where it ships from, with a total in
  dollars, listed as this edition, other editions or possible matches. Links search Amazon, Walmart, Half Price Books and
  Barnes & Noble too. A CD MusicBrainz doesn't list yet (new, local or rare releases) can be searched for on the
  stores by name. Nothing needs an account or a sign-in. Album pages have **Shop for This CD** in their … menu.

## 1.19.0

- **Sort albums and songs on the iPhone.** The Albums grid has the Mac's orders (Date Added, Title, Artist, Release
  Year, Most Played, Recently Played) in its menu, with the same line under each album saying when it was added or
  played. Songs can be sorted by title, artist, album, composer, year, time, format or date added, either way round.
- **Label stickers on the hinge.** On the Mac and the iPhone, an album's label number now sits on a tall sticker across
  the top of the jewel case's hinge, where it goes on the real case, reading from bottom to top; covers shown without
  their case have it in the top-left corner.
- **CDs, downloads and borrowed CDs look different.** An album you own is now either a CD or a download (**Your Copy ›
  Format** on its page in the Mac app). A CD you bought has its label on the jewel case; one you borrowed (any album
  you don't own) has a round badge with two arrows, and a download a round dollar-sign badge, on the Mac and the
  iPhone.
- **Prices for imported songs.** The Import page has **Paid** and **Bought** fields for each song (still editable once
  it's imported), and a field for what you paid for all the songs in the list (a whole album, say), split evenly
  across them as you type; changing a song's price changes the total. An album you bought songs from counts as a
  download you own, even if only some of its songs: its page shows it owned since the first song, for their total, and
  so does Insights. **Import** is now ⌘Return, so Return in a text field doesn't import.
- **How you own your music, in Insights.** The Owned pane, on the Mac and the iPhone, shows your albums as CDs,
  downloads and borrowed, with what each cost, how many CDs are labeled and how many downloads are only some of an
  album's songs; **Your Albums** marks the downloads.
- **Newest first on the iPhone page.** The Mac app's iPhone list shows what you added most recently at the top.
- **Removed CDs leave the iPhone page.** Albums, artists and songs that are no longer in the Mac's library drop off its
  iPhone list, so a CD removed on the iPhone no longer lingers there with no songs when it had left the library first.

## 1.18.0

- **Label numbers for your CDs.** When you say you own an album in the Mac app (on its page, or when ripping a CD),
  give it the number on the sticker you put on the case, so you can find it on the shelf later. The next number in
  your series is filled in for you, a number already used on another album is pointed out, and
  **Insights › Owned › Your Albums** lists them **By Label**.
- **Covers in jewel cases.** Album pages and the Albums grid, on the Mac and the iPhone, show each cover as a CD in
  its jewel case: the ribbed hinge, the black tray, the tabs and the shine on the clear lid.
- **Show only the CDs you own.** The Albums page has an **All Albums / Owned** switch on the Mac, and a filter
  menu on the iPhone.
- **Label stickers instead of the Owned badge.** The little disc on owned albums' covers is gone; an album with a
  label number shows it on a small white sticker in the corner instead.
- **Your Copy is read-only on the iPhone.** The album page shows the label number, purchase date and price, so you can
  find the CD at home, but ownership is now edited only in the Mac app.
- **Faster AccurateRip checks of an album.** Checking an album from its page stops as soon as one CD's listing
  matches every track, no longer keeps the whole album's audio in memory, and shows which track it's on (and which
  pressing, when several could be the CD you ripped), with **Cancel**. An album whose tracks all passed already isn't
  checked again: the menu says **AccurateRip: All Tracks Accurate**.

## 1.17.0

- **The iPhone app is on the App Store**, free, as
  [Dave's Music Library](https://apps.apple.com/us/app/daves-music-library/id6822005512). The README and the
  [website](https://davidlago.github.io/music-library/) link to it.
- **Check rips with AccurateRip.** After ripping a CD, every track is compared with other people's rips of the same CD
  in [AccurateRip](https://www.accuraterip.com). A track that isn't bit for bit the same as theirs was misread: a
  scratch or smudge the drive didn't report, which you'd otherwise only notice as a skip or glitch while listening.
  It's marked **Misread** on the CD page and with a red mark on the album page (hover over it for what it means), and
  the disc isn't ejected while a track is misread. Pressings with the audio slightly earlier or later than the one in
  AccurateRip are recognized too.
- **Rip Again** fixes a misread track while the disc is in: it reads the track up to 5 times and combines the reads
  sample by sample, and when the majority still gets a damaged spot wrong, it tries the versions of each spot the reads
  gave until AccurateRip confirms one. The file is replaced only once AccurateRip confirms it, keeping the song's plays,
  likes and playlists, and Rip Again can be tried again. Ripping a track that's already in the library from the CD page
  works the same way, instead of adding a second copy.
- **Check albums you ripped before**, without the disc: **Check with AccurateRip** in the **…** menu of an album page
  finds the CD they were ripped from among the ones MusicBrainz lists for the album.
- **Remove songs and albums from the library anywhere.** **Remove from Library…** is now in the context menu of songs
  on album and artist pages and in playlists, of albums in the Albums grid, search results and artist pages, and in the
  **…** menu on an album page, not only in song lists. The files go to the Trash (with album and artist folders left
  with nothing but a cover), so a defective song or album can be ripped again. A removed song also leaves the play
  queue; if it was playing, the next song plays.
- **iPhone: Play starts the first time.** Playing an album or song at a different sample rate from the last one no
  longer stops right away until Play is tapped again: switching the output's rate was taken for an interruption.

## 1.16.0

- **Try the iPhone app without a Mac.** **Explore a Sample Library** on the empty Library tab opens a sample library
  built into the app: fictional artists and albums, with songs synthesized for it and covers drawn for it, listening
  history, likes and owned albums, so every page, Insights, Music DNA, the widgets and the Apple Watch app can be tried.
  Nothing done in it goes to the Mac or Last.fm, and your own library replaces it after your first sync (or hide it from
  the Library tab or Settings).
- The website has a [privacy policy](https://davidlago.github.io/music-library/privacy.html) and a
  [support page](https://davidlago.github.io/music-library/support.html).

## 1.15.0

- **Owned albums stand out.** Albums you've marked as owned show a small disc badge in the corner of their cover in
  the album grids: Albums, artist pages and search results on the Mac, and Albums and artist pages on the iPhone.
- **Counts at a glance.** The Mac sidebar shows how many songs, albums and artists the library has. The iPhone's
  Library tab shows counts for Artists, Albums, Songs and Liked Songs, counting only what's on the iPhone when
  **On This iPhone** is chosen.

## 1.14.0

This release changes how releases are made; the Mac and iPhone apps work as in 1.13.0.

- Every release now also goes to TestFlight automatically, as the same version as the Mac app.

## 1.13.0

- **The Mac app is notarized and needs nothing else.** Releases are signed with a Developer ID certificate and notarized
  by Apple, so the app opens like any other: no more **Open Anyway** in Privacy & Security. It includes its own ffmpeg,
  ffprobe and fpcalc, so Homebrew's ffmpeg and chromaprint aren't needed anymore, and AcoustID fingerprinting works with
  just an API key. **Settings ▸ General ▸ Tools** shows "Included with the app". After updating, macOS asks once more to
  allow keychain access; choose **Always Allow**.
- **The iPhone app is on TestFlight** for invited testers; see the
  [iPhone app](https://davidlago.github.io/music-library/docs/iphone.html) guide. Building it with Xcode still
  works.
- When a sync doesn't fit on the iPhone, the iPhone now stops it, before deleting or copying anything, and says how much
  space it needs; it no longer tells the Mac how much space it has free.

## 1.12.0

This release is for the iPhone app; the Mac app is unchanged, and syncing works as in 1.11.0. Rebuild the iPhone app from
Xcode to get it (see the [iPhone app](https://davidlago.github.io/music-library/docs/iphone.html) guide).

- **iPhone widgets.** Listening (time listened in the past 7 or 30 days, a bar per day, your streak and top artists,
  songs and albums), Now Playing (with play/pause, previous, next and like buttons that work without opening the app),
  Recent Purchases (what you bought lately and spent this year), Rediscover (favorites you haven't played in months, with
  Play) and Library (its size, how much is on the phone, what was added last). Listening and Now Playing are on the lock
  screen too. Tapping one opens its album, Now Playing or Insights.
- **An Apple Watch app.** A remote for the iPhone's player (play/pause, skip, like, and starting Liked Songs, a shuffle or
  an album), your listening and purchases, and complications for listening time, the song playing and this year's
  purchases. It installs with the iPhone app and needs watchOS 26 or later.
  [Screenshots](https://davidlago.github.io/music-library/docs/widgets-and-watch.html).
- The iPhone app's icon no longer has a white frame around it.
- To use your own bundle identifier for the iPhone app, set `APP_BUNDLE_ID` (not `PRODUCT_BUNDLE_IDENTIFIER`) in
  `iOS/Local.xcconfig`; the widgets, watch app and app group are named after it.

## 1.11.0

- **Your whole library on the iPhone.** Every sync now sends the details of the entire library (every album and artist
  with their covers and photos, descriptions, ratings, credits, listening history and ownership), not just the music on
  the phone, so you can browse all of it there; what isn't on the phone is dimmed.
- **Download and remove music from the iPhone.** Tap **Download** on any album, artist or playlist (or a song) and the
  phone gets it from the Mac over Wi-Fi as soon as Music Library is open there; **Remove from iPhone** frees the space at
  once. The Mac keeps listening for its paired phones while it runs (macOS may ask once to allow incoming connections),
  and its **iPhone** page shows what was taken off the phone. The phone's Library tab shows **All Music** or only what's
  **On This iPhone**. Update both apps together: this sync works only between this version of each.
- **The Mac's album and artist pages on the iPhone.** Album pages have the description, rating, genres, your listening,
  the release's full track list, release details, credits (which open Music DNA), links and **Your Copy**, which you can
  edit on the phone. Artist pages have the photo, bio, links, concerts near you (with the Mac's concert settings), albums
  and most played songs. A song's menu has **Song Info**.
- **Music DNA and Insights on the iPhone,** with the same graph, collaborators, charts, rankings and fun facts as the Mac,
  for the Library, Listening and Owned panes.

## 1.10.0

- **What you do on the iPhone comes back to the Mac.** Like and unlike songs on the phone (in Now Playing or a song's
  menu); each sync brings those changes and the phone's listening history back to the Mac, so Liked Songs, play counts and
  Insights cover both. The phone scrobbles its own plays, so nothing is scrobbled twice. Update both apps together: this
  sync works only between this version of each.
- **Last.fm on the iPhone without typing keys.** If the Mac is connected to Last.fm and the phone isn't, the next sync
  connects the phone with the Mac's account.

## 1.9.0

- **Sync to the iPhone over Wi-Fi.** Pair the iPhone app with the Mac once (a code the phone shows, typed on the Mac),
  then choose what goes on the phone with **Add to iPhone** in any album, artist, playlist or song menu. **Sync Now** on
  the Mac's new **iPhone** page copies new and changed files, removes what you took off the list (the first sync asks
  before removing anything) and updates the phone's library, playlists and Liked Songs. Syncs are encrypted with a key
  the two exchange when pairing, and an interrupted sync leaves only complete files on the phone.
- The iPhone app has a **Sync** tab for pairing and syncing; keep it open while a sync runs.

## 1.8.0

- **iPhone app (first version).** Play part of your library offline on an iPhone (iOS 27), through a USB DAC at each
  song's own sample rate, with gapless playback between songs at the same rate, the Mac's search, playlists, Liked Songs
  and covers, lock screen controls, and Last.fm scrobbling. It's installed from Xcode for now; see
  [iPhone app](https://davidlago.github.io/music-library/docs/iphone.html) in the guide.
