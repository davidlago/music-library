# App Store listing

What's entered in [App Store Connect](https://appstoreconnect.apple.com) for the iPhone app (with its widgets and
Apple Watch app), live at https://apps.apple.com/us/app/daves-music-library/id6822005512. Keep it in step with the app,
the README and the [user guide](../guide/README.md); [docs/distribution.md](../distribution.md#the-app-store) says how a
version is submitted.

## Screenshots

All taken from a real library (the developer's own, synced from the Mac app), in light mode, with the status bar set to
9:41 (`xcrun simctl status_bar … override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4
--wifiBars 3`) and captured with `xcrun simctl io <device> screenshot`:

- `iphone-6.3/` (1206 × 2622, iPhone 18 Pro simulator): the required "iPhone with Dynamic Island (medium display)" set
  that App Store Connect scales for every iPhone.
- `iphone/` (1320 × 2868): the optional 6.9-inch "large display" set, the same screens scaled up (the two sizes have the
  same proportions). Replace the old 6.9-inch set in App Store Connect too, or delete it there, so large iPhones don't
  keep showing the old screenshots.
- `watch/` (416 × 496, the Apple Watch paired with the iPhone 18 Pro simulator; its status bar can't be overridden).

In order: Physical (Find by Label), an item page (CD #14), records to digitize, Albums, an album page, an artist page,
Listening, Music DNA; on the watch: Now Playing, Physical, Find by Label.

The review demo video is made with `xcrun simctl io booted recordVideo` from the sample library and isn't committed.

## App information

| Field | Value |
|---|---|
| Name | Dave's Music Library |
| Subtitle | Your CDs, vinyl and music |
| Category | Music |
| Content rights | Contains third-party content (artist and album descriptions from Wikipedia, photos from Wikimedia Commons and Deezer, covers from the Cover Art Archive, looked up by the Mac app and shown with credit; the screenshots show the developer's own albums with their covers) |
| Age rating | 4+ (every question answered None or No; links open in Safari, so no unrestricted web access) |
| Privacy policy URL | https://davidlago.github.io/music-library/privacy.html |
| Support URL | https://davidlago.github.io/music-library/support.html |
| Marketing URL | https://davidlago.github.io/music-library/ |
| Copyright | 2026 Dave Lago |
| Price | Free, all territories |
| EU trader status | Not a trader |

The subtitle can only change with a new version.

## App Privacy

The developer collects nothing, but optional features send data to other companies, so the answers are:

- **Usage Data ▸ Product Interaction** (music listening data): sent to Last.fm when you connect your account. Linked to
  you (your Last.fm account), used for App Functionality, not for tracking.
- **Location ▸ Coarse Location**: the area searched for concerts (a geohash cell, from the ZIP code entered on the Mac)
  goes to Ticketmaster and JamBase when the Mac has keys for them. Not linked to you, App Functionality, not for
  tracking.

**To decide before submitting 1.24 (the Radio DJ):** with a Claude API key from the user's Mac, the iPhone sends the
page being viewed (album or artist details, the user's copies and plays of it), the user's questions and the rows of
collection searches to Anthropic, with the user's own key. That's likely **User Content ▸ Other User Content** (the
questions) and **Usage Data ▸ Product Interaction** (plays sent as context), linked to the user's own Anthropic account,
App Functionality, not for tracking. App Review's guideline 5.1.2(i) also asks apps to disclose where personal data goes
to a third-party AI and get permission first; the DJ only runs when the user presses its button after adding their own
key, but a one-time notice on the phone ("The DJ sends this page and your questions to Anthropic with your key") may be
needed if review asks.

**Since photos for the DJ (after 1.25.1):** photos the user takes or picks in the DJ's sheet go to Anthropic too
(re-encoded without location or camera metadata), which adds **User Content ▸ Photos or Videos**, linked to the user's
own Anthropic account, App Functionality, not for tracking. The camera needs `NSCameraUsageDescription` (in
`iOS/MusicLibraryMobile-Info.plist`); the photo library goes through the system picker, which needs no permission.

**Since OpenRouter models for the DJ (after 1.26.0):** with an OpenRouter key and model chosen on the Mac, the same data
goes to OpenRouter (and the model's provider) instead of Anthropic, with the user's own key. Same privacy label
categories; the review notes and privacy policy name OpenRouter as a possible recipient.

**Since iCloud backup (1.30.0):** the phone reads the library, covers and songs from the Mac's backup in
the app's private iCloud container, and writes its plays, likes and download requests there. That's the user's own
iCloud, which the developer can't access, so it isn't data the developer collects: the privacy label doesn't change.
The TestFlight and App Store builds need the iCloud entitlement (`ICLOUD` repository variable for CI, `ICLOUD=1` for
`scripts/testflight.sh`).

**Since loved tracks (1.43.0):** liking or unliking a song loves or unloves it on Last.fm (artist and title) when the
account is connected. That's the same **Usage Data ▸ Product Interaction** sent to Last.fm already: the label doesn't
change.

Nothing else leaves the phone except to the user's own paired Mac (local network or the user's own iCloud) and watch. No tracking, no ads, no
analytics. Export compliance: `ITSAppUsesNonExemptEncryption = NO` (only the encryption built into iOS).

## Version text

**Promotional text** (at most 170 characters; can change at any time without a review, but doesn't carry over to a new
version):

```
New: a Buy List that watches prices, what each of your records is worth, and a Shop tab to scan barcodes in record stores, with previews of every song.
```

**Keywords** (at most 100 characters):

```
cd,vinyl,record,collection,shelf,flac,lossless,offline,hi-res,dac,scrobble,lastfm,dj,musicbrainz
```

**Description** (at most 4,000 characters; changes only with a new version):

```
Your CDs, your records and your music files, on your iPhone and Apple Watch. Dave's Music Library is the companion to Music Library for Mac, a free and open-source app for people who own their music: catalog your CDs and vinyl with a label number on every case, rip and digitize them, tag everything from MusicBrainz, and explore your collection in ways streaming apps don't.

Your shelf, by its label
Every CD and record you own comes over from your Mac, ripped or not, in its jewel case or sleeve, with its edition, label number, purchase date and price, and what it's worth now. Find by Label shows what's at a number and what sits on either side of it, so you can go and grab it from the shelf. On Apple Watch, turn the Digital Crown to a label, even away from your iPhone. Or ask Siri: "Find CD 12 in Music Library".

Every album and artist
Browse your whole digital collection with the Mac's album and artist pages: descriptions, ratings, credits, the full track list, your copies and your plays. Choose which music to keep on the phone; everything else can still be browsed and downloaded when you want it, from your Mac over Wi-Fi or from its backup in your own iCloud when the Mac isn't nearby, and Ready to Download lists the CDs and records you've digitized that aren't on the phone yet.

A radio DJ who knows your records
With your own Claude API key (set up in the Mac app), tap the radio button on any page and a DJ tells you the story behind what you're looking at: who made it, who played on it and how it connects to everything else you own. Ask anything; the DJ checks the web and searches your own collection to answer, with links to your albums and previews of songs you don't have.

Play it properly
Gapless playback when songs share a sample rate, and with a USB DAC the output switches to each song's own rate. AirPlay to speakers and TVs. Lock screen and Control Center controls, a play queue with Play Next, Liked Songs, and your queue kept between launches.

Insights and Music DNA
See what you own (how much is digitized, your free label numbers, what you've spent, what your collection is worth now and the cost per play), what your music files are made of, and a listening report for the last week, month, year or all time: top artists, albums and songs, what was new to you, your listening clock and forgotten favorites. Music DNA maps who played, wrote and produced with whom.

Take it record shopping
The Shop tab is made for record stores and fairs: scan a barcode (or type a name) and see what it's worth on Discogs and eBay, whether you already own it and where to buy it, and preview every song or open it in Apple Music. Your Buy List keeps what each album you're after goes for and flags a deal; it's the same list on your Mac. With the Radio DJ, snap the record you're holding: your crate-digging friend works out the pressing, checks your collection and tells you whether it's worth taking home.

Widgets and Apple Watch
Home and lock screen widgets for what's playing (with controls), your listening, your physical collection and next labels, your digital collection and albums to rediscover. On Apple Watch: a remote for your iPhone, your listening, and Find by Label.

Your library stays yours
No account, no ads, no tracking. Your iPhone and Mac sync directly over your Wi-Fi network, encrypted, or through your own iCloud when the Mac backs up there. Plays and likes go back to your Mac, and you can scrobble to Last.fm. What you own is edited in the Mac app and shown read-only on the phone.

No Mac app yet? Tap Explore a Sample Library to try everything with fictional artists, CDs and records.

Get the companion Mac app
Your music comes from Music Library for Mac (free, macOS 14 or later): it catalogs your CDs and records, imports, rips and digitizes your music, then syncs both collections to your iPhone. Download it, and find the full documentation and the source code, at https://davidlago.github.io/music-library/
```

**What's New in 1.43.1**: use 1.43.0's text below. 1.43.1 fixes a crash on opening the app after a Spin This had
finished more than an hour before, a bug that came with Spin This in 1.41.0, which was never submitted, so the App Store
version has nothing to fix.

**What's New in 1.43.0** (never submitted: 1.43.1 uses its text; the live version is 1.36.2, so it's 1.42.1's text
below with a Last.fm section first):

```
Last.fm
• Songs you like are now loved on Last.fm, and unliking one unloves it. Turn it off in Settings ▸ Last.fm. Likes made offline go out when you're back online.

Discogs
• Discogs now asks for an account for everything apps read from it. The Shop's search and prices and what your CDs and records are worth use the Discogs account you connect on your Mac (Settings ▸ Discogs, then sync), and say so when it's missing instead of showing an error.
• A copy's value is no longer replaced with "nothing on Discogs" when Discogs can't be read.

Spin This
• Playing a CD or record on your own turntable or CD player? Tap Spin This on its page and it's scrobbled to Last.fm too. Put it on now and the app follows along by the track lengths (in the mini player, waiting for you to flip at the end of each side), or tick what you already heard and when you finished.

Open in Apple Music
• Album pages, and the pages of your CDs, records and downloads, now open the album in the Music app, ready to play: for a CD you haven't ripped or a record you haven't digitized yet, or to hear Apple's own master. When Apple Music doesn't seem to have it, Search Apple Music looks for it there.

A new look
• Dark mode is now a record shop at night: warm ink pages, cream type and a brass accent. Light mode is the same shop by day: cream paper and ink.
• Album, artist and copy pages lead with the title in bold poster type, the artist in italic, and a brass Play button. Genres are coloured tags, and album notes and biographies are set in a serif.
• Insights, the Listening report and your collection's counts use the same bold numbers; sections open with a short brass bar.
• Music DNA's people are purple (performance), teal (writing) and orange (production).
• The widgets and the Apple Watch app wear the same colours and type.
```

**What's New in 1.42.1** (never submitted: 1.43.0's text covers it; the live version is 1.36.2, so it's 1.41.0's text
below with a Discogs section first; 1.42.0 only changed the Mac app):

```
Discogs
• Discogs now asks for an account for everything apps read from it. The Shop's search and prices and what your CDs and records are worth use the Discogs account you connect on your Mac (Settings ▸ Discogs, then sync), and say so when it's missing instead of showing an error.
• A copy's value is no longer replaced with "nothing on Discogs" when Discogs can't be read.

Spin This
• Playing a CD or record on your own turntable or CD player? Tap Spin This on its page and it's scrobbled to Last.fm too. Put it on now and the app follows along by the track lengths (in the mini player, waiting for you to flip at the end of each side), or tick what you already heard and when you finished.

Open in Apple Music
• Album pages, and the pages of your CDs, records and downloads, now open the album in the Music app, ready to play: for a CD you haven't ripped or a record you haven't digitized yet, or to hear Apple's own master. When Apple Music doesn't seem to have it, Search Apple Music looks for it there.

A new look
• Dark mode is now a record shop at night: warm ink pages, cream type and a brass accent. Light mode is the same shop by day: cream paper and ink.
• Album, artist and copy pages lead with the title in bold poster type, the artist in italic, and a brass Play button. Genres are coloured tags, and album notes and biographies are set in a serif.
• Insights, the Listening report and your collection's counts use the same bold numbers; sections open with a short brass bar.
• Music DNA's people are purple (performance), teal (writing) and orange (production).
• The widgets and the Apple Watch app wear the same colours and type.
```

**What's New in 1.42.0** (never submitted: 1.42.1's text covers it): 1.42.0 only changed the Mac app, so it used
1.41.0's text below.

**What's New in 1.41.0** (the live version is 1.36.2, so it covers 1.40.0's Open in Apple Music and 1.38.0's new look
too; 1.39.0 only changed the Mac app):

```
Spin This
• Playing a CD or record on your own turntable or CD player? Tap Spin This on its page and it's scrobbled to Last.fm too. Put it on now and the app follows along by the track lengths (in the mini player, waiting for you to flip at the end of each side), or tick what you already heard and when you finished.

Open in Apple Music
• Album pages, and the pages of your CDs, records and downloads, now open the album in the Music app, ready to play: for a CD you haven't ripped or a record you haven't digitized yet, or to hear Apple's own master. When Apple Music doesn't seem to have it, Search Apple Music looks for it there.

A new look
• Dark mode is now a record shop at night: warm ink pages, cream type and a brass accent. Light mode is the same shop by day: cream paper and ink.
• Album, artist and copy pages lead with the title in bold poster type, the artist in italic, and a brass Play button. Genres are coloured tags, and album notes and biographies are set in a serif.
• Insights, the Listening report and your collection's counts use the same bold numbers; sections open with a short brass bar.
• Music DNA's people are purple (performance), teal (writing) and orange (production).
• The widgets and the Apple Watch app wear the same colours and type.
```

**What's New in 1.40.0** (never submitted: 1.41.0's text includes it; the live version is 1.36.2, so it covers 1.38.0's
new look too; 1.39.0 only changed the Mac app):

```
Open in Apple Music
• Album pages, and the pages of your CDs, records and downloads, now open the album in the Music app, ready to play: for a CD you haven't ripped or a record you haven't digitized yet, or to hear Apple's own master. When Apple Music doesn't seem to have it, Search Apple Music looks for it there.

A new look
• Dark mode is now a record shop at night: warm ink pages, cream type and a brass accent. Light mode is the same shop by day: cream paper and ink.
• Album, artist and copy pages lead with the title in bold poster type, the artist in italic, and a brass Play button. Genres are coloured tags, and album notes and biographies are set in a serif.
• Insights, the Listening report and your collection's counts use the same bold numbers; sections open with a short brass bar.
• Music DNA's people are purple (performance), teal (writing) and orange (production).
• The widgets and the Apple Watch app wear the same colours and type.
```

**What's New in 1.39.0**: 1.39.0 only changed the Mac app, so use 1.38.0's text below (the live version is 1.36.2).

**What's New in 1.38.0** (the live version is 1.36.2; 1.37.0 only changed the Mac app):

```
A new look
• Dark mode is now a record shop at night: warm ink pages, cream type and a brass accent. Light mode is the same shop by day: cream paper and ink.
• Album, artist and copy pages lead with the title in bold poster type, the artist in italic, and a brass Play button. Genres are coloured tags, and album notes and biographies are set in a serif.
• Insights, the Listening report and your collection's counts use the same bold numbers; sections open with a short brass bar.
• Music DNA's people are purple (performance), teal (writing) and orange (production).
• The widgets and the Apple Watch app wear the same colours and type.
```

**What's New in 1.36.2** (submitted 2026-11-19; the live version is 1.34.0, so it covers the iPhone changes of 1.35.0,
1.35.1, 1.36.0, 1.36.1 and 1.36.2; 1.35.1 and 1.36.2 only changed the Mac app):

```
Pressing and condition
• A CD's or record's page now shows its pressing and condition, entered in Music Library on your Mac: the runouts for each side (or each disc) and a grade for the record or disc and for its sleeve or case, on the Goldmine scale Discogs uses.
• A Grading Guide on the copy's page explains each grade for a record, a CD and a sleeve or case, with drawings of the wear to look for.
• Search your collection by runout: and grade: (grade:vg+, grade:>=vg+, grade:none).

What your records are worth
• What a copy is worth now comes from Discogs alone: its own pressing at Discogs' suggested price for its grade (Very Good to Near Mint when it isn't graded), else what that pressing has sold for on Discogs, else its cheapest copy for sale.
• The Shop's price at the top is now Discogs' suggested price for the album's most common pressing.

Also
• Songs removed on your Mac and added back (the CD ripped or the record digitized again) get back their plays, listening history and like.
```

**What's New in 1.34.0** (the live version is 1.31.0, so it covers the iPhone changes of 1.32.0, 1.32.1, 1.33.0 and
1.34.0; 1.32.0–1.33.0 were never submitted):

```
Your Buy List
• Look an album up in the Shop (or scan its barcode) and tap Add to Buy List: it keeps what the album goes for now, the cheapest copy for sale on Discogs or eBay and the fair price, and how that moved since the last check.
• Set the most you'd pay, and albums at or under it go to the top. Refresh Prices checks them all again; open one for its price history.
• It's the same list in Music Library on your Mac: what you add, change or remove on either side syncs, over Wi-Fi or iCloud.

What your records are worth
• A CD's or record's page shows What It's Worth: what that edition sells for on Discogs and eBay, against what you paid, with the full price guide.
• Insights ▸ Owned adds Collection Value (the total, what it has gained, your most valuable copies) and your Buy List.

Take your iPhone record shopping
• A new Shop tab for record stores and fairs: scan a CD's or record's barcode, or type its name, and see a price guide from Discogs and eBay, whether you already own it and where to buy it.
• Listen before you buy: tap any song for a 30-second preview, or Open in Apple Music to play the album with your subscription.
• Recent Finds keeps what you looked up, here or on your Mac, on both.
• Connect Discogs on your Mac and sync to add suggested prices by condition and the versions in your Discogs collection. Sign in to eBay in Settings ▸ Shop (optional, on eBay's own page) to add what copies recently sold for.
• With the Radio DJ set up, tap Show a Record and snap what you're holding: your crate-digging friend, a bargain-hunting audiophile collector, works out which pressing it is, prices it, checks your collection and tells you whether it's worth taking home.

AirPlay
• Send your music to AirPlay speakers and TVs from Now Playing, several at once, without gaps between songs.

Also
• Songs start right away, even big hi-res files.
• The reminder to turn the volume all the way up for bit-perfect output now also shows for USB-C DACs iOS lists as headphones.
• When the iPhone can't use iCloud, it says why (not signed in, or iCloud Drive turned off for the app), and keeps your plays and likes until it can.
• Insights, Music DNA and the DJ's conversation look the same as on the Mac, artist pages are tinted by the artist's photo, and record sleeves get the Mac's cardboard finish.
```

**What's New in 1.33.0** (never submitted: 1.34.0's text includes it):

```
Take your iPhone record shopping
• A new Shop tab for record stores and fairs: scan a CD's or record's barcode, or type its name, and see a price guide from Discogs and eBay, whether you already own it (on your shelf or in your digital collection) and where to buy it. Albums you look up are kept as Recent Finds.
• Connect Discogs on your Mac and sync to add Discogs' suggested prices by condition and the versions already in your Discogs collection. Sign in to eBay in Settings ▸ Shop (optional, on eBay's own page) to add what copies recently sold for.
• With the Radio DJ set up, tap Show a Record and snap what you're holding: your crate-digging friend, a bargain-hunting audiophile collector, works out which pressing it is (or shows you the likely albums to pick, or asks for a photo of the back), prices it, checks your collection and tells you whether it's worth taking home.

Everywhere
• Insights, Music DNA and the DJ's conversation now look the same as on the Mac: the Listening banner names your top artist, the Owned pane groups artists, genres, eras and labels under pickers, and artist pages are tinted by the artist's photo.
• Record sleeves get the Mac's cardboard finish, and a download album with only some songs bought says so.
```

**What's New in 1.31.0** (submitted 2026-11-01 in place of 1.30.0, which was taken out of review; the live version
is 1.24.0, so it covers the iPhone changes of 1.25–1.31):

```
Your Mac's iCloud backup
• With iCloud backup turned on in Music Library for Mac, your library, covers and photos stay up to date from your own iCloud, even when the Mac isn't nearby. A new iPhone gets your library without pairing, and shows it arriving instead of an empty screen.
• Download gets songs from the backup when your Mac isn't on the same Wi-Fi, and from the Mac as before when it is.
• Music your Mac keeps only in iCloud (offloaded there to save space) comes to your iPhone straight from iCloud, right after a Wi-Fi sync.
• Your plays, likes and downloads reach the Mac through iCloud too.
• Settings ▸ iCloud shows when the library was last updated, with Check Now.

A new home
• Four tabs: Listen Now (the album playing or played last, what you've been playing, its neighbors on the shelf, your week and what's up next), Collection (your CDs and records, then your digital collection), Explore (Artists, Music DNA and Insights) and Search. Sync and Settings are at the top of Listen Now.
• One look in Light and Dark, following your iPhone, or always Light or Dark in Settings.

Radio DJ
• Show it a photo: tap the camera in the DJ's sheet (touch and hold for your photo library), and it tells you what the record or CD is, which edition, whether you already own it and what a fair price is. Photos are sent without their location.
• Choose the DJ's model on your Mac, from Claude models or models on OpenRouter; your choice comes over at the next sync.
• Going on the air is free: the DJ says hello for your time of day and offers a few questions to start with.
```

**What's New in 1.30.0** (submitted 2026-11-01, then replaced by 1.31.0 before review; the live version was 1.24.0, so it covers the iPhone changes of 1.25–1.30):

```
Your Mac's iCloud backup
• With iCloud backup turned on in Music Library for Mac, your library, covers and photos stay up to date from your own iCloud, even when the Mac isn't nearby. A new iPhone gets your library without pairing.
• Download gets songs from the backup when your Mac isn't on the same Wi-Fi, and from the Mac as before when it is.
• Your plays, likes and downloads reach the Mac through iCloud too.
• Settings ▸ iCloud shows when the library was last updated, with Check Now.

A new home
• Four tabs: Listen Now (the album playing or played last, what you've been playing, its neighbors on the shelf, your week and what's up next), Collection (your CDs and records, then your digital collection), Explore (Artists, Music DNA and Insights) and Search. Sync and Settings are at the top of Listen Now.
• One look in Light and Dark, following your iPhone, or always Light or Dark in Settings.

Radio DJ
• Show it a photo: tap the camera in the DJ's sheet (touch and hold for your photo library), and it tells you what the record or CD is, which edition, whether you already own it and what a fair price is. Photos are sent without their location.
• Choose the DJ's model on your Mac, from Claude models or models on OpenRouter; your choice comes over at the next sync.
• Going on the air is free: the DJ says hello for your time of day and offers a few questions to start with.
```

**What's New in 1.24.0** (the live version is 1.23.0; 1.23.1 and 1.23.2 only changed the Mac app):

```
A radio DJ
• With a Claude API key added in the Mac app's Settings ▸ Radio DJ (it comes over when you sync), tap the radio button at the top of any page and a DJ tells you the story behind the album or artist you're looking at, then answers your questions, checking facts on the web and showing its sources.
• It can search your own collection ("what else do I have by them, most played first?"); the search runs on your iPhone and only the matching rows are sent.
• Albums and artists you own are links, songs on your iPhone play right from the DJ, and songs you don't own play a 30-second preview.
• Swipe the DJ away to keep browsing while it stays on the air; tap the radio button (red while it's on) to bring it back. Settings shows what it has cost this month.

Also
• Syncing is more reliable right after opening the Mac app.
```

## App Review

**Sign-in required:** No.

**Notes:**

```
Dave's Music Library is the iPhone companion of Music Library for Mac, a free, open-source macOS app (https://github.com/davidlago/music-library, notarized downloads at https://github.com/davidlago/music-library/releases, documentation at https://davidlago.github.io/music-library/docs/). The Mac app holds the user's physical collection (the CDs and records they own) and digital collection (their music files) and syncs a copy of them to the iPhone over the local network.

To review without a Mac: on the first screen, tap "Explore a Sample Library". It opens a library built into the app (fictional artists and albums; the songs were synthesized for it, and the covers and pictures were drawn for it), so nearly every feature can be tried: Listen Now (what's playing and what you've been playing), the Collection tab (CDs and records with label numbers, Find by Label, items with no digital copy, Ready to Download, then the digital collection: browsing, downloads), playback with lock screen controls, likes, Explore (Insights, Music DNA), the widgets, the Apple Watch app (Physical page and Find by Label) and the Siri phrase "Find CD 3 in Music Library". Nothing done in the sample is sent anywhere, and the user's own library replaces it after their first sync.

To sync your own music: install the Mac app, tap Sync at the top of the iPhone's Listen Now tab, then tap "Pair with a Mac", then enter the code it shows in the Mac app (iPhone in the sidebar). Both need to be on the same Wi-Fi network; the app asks for local network access for this. The attached video shows the sample library and the pairing screen.

The screenshots show the developer's own library, synced from the Mac app.

Optional: with iCloud backup turned on in the Mac app (Settings ▸ iCloud), the phone also reads the library and downloads songs from the Mac's backup in the user's own iCloud (the app's private container) when the Mac isn't nearby; Settings ▸ iCloud on the phone shows it. The sample library doesn't use iCloud.

Optional features need the user's own accounts or keys, entered by the user: Last.fm scrobbling (Settings, with a Last.fm API key), concerts on artist pages (Ticketmaster or JamBase keys set on the Mac) and the Radio DJ (the user's own Anthropic Claude API key or OpenRouter key, entered in the Mac app and handed to the phone when they sync; without one, the DJ doesn't appear at all). The DJ runs only when the user taps its button, and sends the page being viewed and the user's questions to Anthropic with the user's own key.

The Shop tab works without any account: it searches Discogs' public database for what the user types or scans, and reads eBay's public listings for the album. The barcode scanner uses the camera on the device only; nothing it sees is kept or sent except the barcode's digits. Optionally the user can sign in to eBay on eBay's own sign-in page shown in the app (the app never sees the password, only eBay's cookies) to see recent sold prices, and a Discogs token set up in the Mac app adds Discogs' suggested prices. With the Radio DJ set up, the Shop's "Show a Record" sends the photo the user takes to Anthropic (or OpenRouter) with the user's own key, like the DJ's photos.

The Buy List (Collection tab and the Shop tab) keeps albums the user wants to buy, with prices read from the same public Discogs and eBay pages as the Shop; it works in the sample library too. A CD's or record's page shows what that copy is worth, read from Discogs alone (its public release pages, plus its suggested prices when a Discogs token is set up; at most once a day per item). The Shop's track lists and 30-second song previews come from Apple's public iTunes Search API, and "Open in Apple Music" opens the album in Apple's Music app with a music:// link; nothing is bought or played through the app's own player except the previews.
```

**Attachment:** the demo video (`build/app-store/review-demo.mp4`).

## The Mac app (Mac App Store)

The Mac app has its own App Store Connect record, **Dave's Music Library Desktop** (app ID 6836856394, SKU
`music-library-macos`, bundle ID `io.github.davidlago.MusicLibrary`; the iPhone app's bundle ID differs, so it can't be a
second platform of the iPhone record). The store build is sandboxed; the Developer ID download from GitHub isn't
(docs/distribution.md ▸ The Mac App Store). App Information, App Privacy, the age rating and pricing are the iPhone
app's answers above, entered again for this record: the same third-party services, with the same data.
Availability: every territory except China mainland, whose App Compliance forms (Security Assessment, AI Generated or
Synthetic Content) block a new app's submission; turn it on once they're filled in. First submitted as 1.37.0 on
2026-11-19; after ten days in the queue that submission was cancelled and the same version page went in as
1.40.0 (build 202611292205) on 2026-11-30. Apple rejected that under Guideline 5.2.5 (2026-12-22): the record was named "Dave's Music Library for
Mac", and Apple's trademark terms can't be in the app name. Renamed to "Dave's Music Library Desktop" (the iPhone
record already has "Dave's Music Library"), and the same page went back as 1.43.1 (build 202612132134) on
2026-12-23. Keep Mac, macOS and other Apple product names out of this record's name and subtitle.

**Screenshots** (`mac/`, 2880 × 1800, no alpha): the sample library in a sandboxed test build
(`BUNDLE_ID=local.musiclibrary.sandboxtest SANDBOX=1 scripts/build-app.sh`), opened from a copy under another folder
name so Listen Now doesn't show the sample banner, light mode, the window at 1440 × 900 points (its saved `NSWindow
Frame` default), captured with `screencapture -l <window id> -o -x` while in front and flattened onto white with
ffmpeg. In order: Listen Now, the Shelf, a record's page, Insights ▸ Listening, Insights ▸ Owned, Music DNA, an artist
page.

**What's New:** none: the version in review, 1.43.1, is the Mac record's first. The texts below were written for
versions that never went to review; a later version's text leaves out what 1.43.1 already brings (all of them).
**What's New in 1.43.0** (it covers 1.42.2's
Discogs sync fix, 1.42.1's Discogs fixes, 1.42.0's Import Files and 1.41.0's Spin This too; leave out what a version
submitted since has already announced):

```
Loved tracks: with Last.fm connected, songs you like are now loved on Last.fm, and unliking one unloves it. Likes made offline go out when you're back online, and Love All Liked Songs… in Settings ▸ Last.fm sends the ones you liked before. Turn it off with Love liked songs on Last.fm.

Big syncs to Discogs go through: the app paces its requests to Discogs, and when Discogs asks it to wait, it waits and carries on instead of failing.

Searching Discogs works again: Discogs now asks for an account for everything apps read from it, so searching it in Add to Collection or Change Edition… failed with an error. Connect your Discogs account once in Settings ▸ Discogs (the token Sync to Discogs and the Shop use) and the edition search, Discogs' runouts, track lists and prices all use it. Without one, the app says to connect it and opens Settings for you.

A copy's value is no longer replaced with "nothing on Discogs" when Discogs can't be read.

Import Files: ripped a CD with another ripper, or transferred a record elsewhere? Click Import Files… on its page and match each file to a track, even files named only by number like TRK1.WAV. They're lined up by length, flagged when a length doesn't agree, tagged as their tracks, and WAV and AIFF are saved as FLAC.

Spin This: playing a CD or record on your own turntable or CD player? Click Spin This on its page and it's scrobbled to Last.fm too. Put it on now and Music Library follows along by the track lengths (Now Spinning takes the player's place and waits for you to flip at the end of each side), or tick what you already heard and when you finished.
```

**What's New in 1.42.1** (never submitted: 1.43.0's text covers it; it covers 1.42.0's
Import Files and 1.41.0's Spin This too):

```
Searching Discogs works again: Discogs now asks for an account for everything apps read from it, so searching it in Add to Collection or Change Edition… failed with an error. Connect your Discogs account once in Settings ▸ Discogs (the token Sync to Discogs and the Shop use) and the edition search, Discogs' runouts, track lists and prices all use it. Without one, the app says to connect it and opens Settings for you.

A copy's value is no longer replaced with "nothing on Discogs" when Discogs can't be read.

Import Files: ripped a CD with another ripper, or transferred a record elsewhere? Click Import Files… on its page and match each file to a track, even files named only by number like TRK1.WAV. They're lined up by length, flagged when a length doesn't agree, tagged as their tracks, and WAV and AIFF are saved as FLAC.

Spin This: playing a CD or record on your own turntable or CD player? Click Spin This on its page and it's scrobbled to Last.fm too. Put it on now and Music Library follows along by the track lengths (Now Spinning takes the player's place and waits for you to flip at the end of each side), or tick what you already heard and when you finished.
```

**What's New in 1.42.0** (1.41.0 was never submitted, so it covers Spin This too):

```
Import Files: ripped a CD with another ripper, or transferred a record elsewhere? Click Import Files… on its page and match each file to a track, even files named only by number like TRK1.WAV. They're lined up by length, flagged when a length doesn't agree, tagged as their tracks, and WAV and AIFF are saved as FLAC.

Spin This: playing a CD or record on your own turntable or CD player? Click Spin This on its page and it's scrobbled to Last.fm too. Put it on now and Music Library follows along by the track lengths (Now Spinning takes the player's place and waits for you to flip at the end of each side), or tick what you already heard and when you finished.

The Import page's bars and Import button no longer sit under the player.
```

**What's New in 1.41.0** (never submitted: 1.42.0's text includes it):

```
Spin This: playing a CD or record on your own turntable or CD player? Click Spin This on its page and it's scrobbled to Last.fm too. Put it on now and Music Library follows along by the track lengths (Now Spinning takes the player's place and waits for you to flip at the end of each side), or tick what you already heard and when you finished.
```

**Promotional text:**

```
Catalog every CD and record you own with a label number on its case, rip and digitize them, and see what your collection is worth. Free and open source.
```

**Keywords:**

```
cd,vinyl,record,collection,rip,ripper,flac,lossless,hi-res,discogs,musicbrainz,scrobble,lastfm,dj
```

**Description:**

```
Music Library is for people who own their music: the CDs and records on your shelf and the files on your Mac. Catalog every copy you own with a label number on its case, rip and digitize them, tag everything from MusicBrainz, and explore your collection in ways streaming apps don't. Free and open source.

Your shelf, by its label
Add a CD or record by barcode, catalog number or name, pick the exact edition from MusicBrainz or Discogs, and give it the next label number. Keep what you paid, when and where, its runouts and its condition on the Goldmine scale. Find by Label shows what's at a number and what sits beside it on the shelf.

Rip CDs and digitize records
Insert a CD and Music Library names it, rips it to FLAC with its cover and tags, and checks every track against AccurateRip, reading a misread track again until it's right. Record your turntable through any audio input, cut the recording into tracks on its waveform, and save them with the release's track list.

A library that looks after itself
Imported music is tagged from MusicBrainz (with AcoustID fingerprints when the tags don't say), organized into Artist / Album folders, and given its cover. Album and artist pages bring descriptions, credits, ratings and photos from Wikipedia, Wikidata and Last.fm.

What it's worth, and what to buy next
Every copy shows what that pressing sells for on Discogs, against what you paid. The Shop finds an album's editions and the cheapest copies for sale across Discogs, eBay and other stores, with previews of every song; your Buy List watches prices and flags a deal.

A radio DJ who knows your records
With your own Claude API key, a DJ tells you the story behind the album or artist you're looking at, searches the web and your own collection to answer your questions, and links straight to your albums.

Insights and Music DNA
How much of your collection is digitized, your free label numbers, what you've spent and what it's worth now; a listening report for the week, month, year or all time; and Music DNA, a map of who played, wrote and produced with whom.

Play it properly
Gapless playback, the output switched to each song's own sample rate and bit depth, a play queue, Liked Songs, and Last.fm scrobbling.

Take it with you
Sync both collections to Dave's Music Library on your iPhone over Wi-Fi, encrypted, or through your own iCloud, which can also back up your library and keep rarely played albums off your Mac. Export albums and playlists to a music player or a drive.

New to it? Choose File > Explore a Sample Library to try everything with fictional artists, CDs and records.

Your library stays yours: no account, no ads, no tracking. Documentation and source code: https://davidlago.github.io/music-library/
```

**Review notes:**

```
Music Library catalogs the CDs and records the user owns and manages their music files. It's free and open source (https://github.com/davidlago/music-library, documentation at https://davidlago.github.io/music-library/docs/); the same app is also distributed outside the store as a notarized download.

To review without a library: on first launch, Listen Now offers "Explore a Sample Library" (also File > Explore a Sample Library). It opens a library built into the app (fictional artists and albums; the songs were synthesized for it, the covers and pictures drawn for it), so nearly every feature can be tried: Listen Now, the Shelf (CDs and records with label numbers), Albums, Songs, playback, album and artist pages, Insights, Music DNA, the Shop and the Buy List. "Use My Own Library" on Listen Now goes back. The sample is never synced or backed up.

The attached video shows the app with the developer's own library: the Shelf, a CD's album page with a song playing and its "What It's Worth" value and copy details, a record waiting to be digitized, Local Library CDs, the Shop looking up a record's price guide and copies for sale, and the iPhone sync page.

Features that need hardware or the user's own accounts:
- Ripping CDs needs a CD drive. In the sandbox the app asks once per inserted disc for permission to read it (an Allow Access button opens the system's open panel at the disc).
- Digitize Vinyl records from an audio input (a turntable through an audio interface); the app asks for microphone access only when recording starts.
- Syncing with the iPhone app (Dave's Music Library on the App Store, ID 6822005512) needs an iPhone on the same Wi-Fi network; the app asks for local network access for this. This is why the app has the com.apple.security.network.server entitlement: for each iPhone the user has paired, the Mac app listens on the local network (an NWListener advertised over Bonjour as _musiclib-mac._tcp, declared in NSBonjourServices, and secured with TLS using a key only that iPhone holds) so the user can start a sync from the iPhone, for example by tapping Download on an album there, and the Mac then sends those songs over Wi-Fi. Without the entitlement the sandbox blocks the listener and the iPhone can't reach the Mac. Nothing listens until an iPhone has been paired (Devices > iPhone in the sidebar), so it can't be seen in the sample library or without an iPhone. The listener is SyncAdvertiser in https://github.com/davidlago/music-library/blob/main/Sources/MusicLibraryCore/SyncTransport.swift
- iCloud backup (Settings > iCloud) uses the app's private container in the user's own iCloud.
- Optional keys or accounts the user enters: Last.fm (scrobbling), AcoustID, Ticketmaster or JamBase (concerts), Discogs (a personal token, for suggested prices and Sync to Discogs), eBay (signed in on eBay's own page, for sold prices), and the Radio DJ (the user's own Anthropic Claude API key or OpenRouter key; without one the DJ doesn't appear). The DJ sends the page being viewed and the user's questions to Anthropic or OpenRouter only when the user asks it something.
- Local Library CDs reads a public library's online catalog (Minuteman Library Network by default) like its website.

The library folder is ~/Music/MusicLibrary by default; another folder the user chooses is remembered with a security-scoped bookmark. The app never modifies the original files it imports.
```

**Attachment:** the review video (the developer's recording of the Mac app, shrunk to 1920 px wide H.264 without
sound), uploaded through the API (`appStoreReviewAttachments`).
