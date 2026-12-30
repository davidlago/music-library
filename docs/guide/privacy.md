# Privacy

Music Library has no account, no cloud service of its own, no ads, no analytics and no tracking. Your library, your
listening history and your settings stay on your devices, and in your own iCloud if you turn on
[iCloud backup](icloud.md). The app talks to other services only to look things up, and
most of them only once you turn them on. The [privacy policy](https://davidlago.github.io/music-library/privacy.html)
has the formal version.

## On the Mac

Everything is in your library folder and your Mac's preferences. API keys, secrets, your library PIN, your Discogs token and
your Claude and OpenRouter keys are kept in your keychain.

| Service | When | What it receives |
|---|---|---|
| MusicBrainz and the Cover Art Archive | Matching, covers, artist and album info | Titles, artists, IDs, barcodes |
| Wikipedia, Wikidata, Wikimedia Commons | Descriptions, photos and chart positions | Artist and album names and IDs |
| Deezer | Artist pictures: downloaded automatically, and when you choose a photo | The artist's name |
| AcoustID | Only with your key, when fingerprinting | An audio fingerprint and the song's length |
| AccurateRip | Checking rips | The disc's identifier |
| Last.fm | Only when you connect it | What you play (and the CDs and records you scrobble with Spin This), the songs you like or unlike (with Love liked songs on Last.fm), and info lookups |
| Ticketmaster, JamBase | Only with your keys | Your artists' names and the area searched (a coarse cell around your ZIP code, not the code itself) |
| Apple's geocoder | When you enter a ZIP code | The ZIP code |
| Your library's catalog website | Only once you open Local Library CDs | Searches, and your card number and PIN if you sign in (sent only to that site) |
| Apple's iTunes Search | When you open an album or copy page (for Open in Apple Music, once per album while the app runs, unless MusicBrainz already links it), a library CD you don't own or an album in the Shop, or ask for a song preview or sample | The album, artist, barcode or song |
| Discogs (your account) | Only with your token (Discogs answers nothing without one), when you search it for an edition you own, and for the track lists of copies found there | What you type (barcode, words or catalog number) and release IDs |
| Discogs (your account) | Only with your token, when you open **Change Cover…** or choose **Find Missing Covers** | Artist and album names, barcodes and catalog numbers, and release IDs |
| Discogs (your account) | Only with your token, when you sync to Discogs | The CDs and records you add or remove there, and barcodes to find their releases |
| Discogs (with your token), eBay, CDandLP, Alibris, Frankfurter | Only when you shop for a CD or record | Its barcode, catalog number or names |
| Discogs (with your token), eBay | When you refresh your Buy List's prices | The album's names, barcode, catalog number or Discogs IDs |
| Discogs (with your token) | When you open a CD's or record's page (its value, at most daily) or choose Update Values | The album's names, barcode, catalog number or Discogs IDs; the pressing's Discogs page is opened for what it sold for |
| Discogs (your account), eBay (signed in) | Only for the Shop's price guide, if you connected Discogs or signed in to eBay | The album's names and Discogs IDs; Discogs reads your collection to see which versions you own. eBay gets its own cookies from the sign-in you made on its page (the app never sees your password) |
| Anthropic (Claude API) | Only with your key, while the Radio DJ is on the air | The page's details, your questions, photos you show it (without location or camera details) and the rows of collection searches it runs |
| OpenRouter (and the model's provider) | Only with your key and an OpenRouter model chosen, while the Radio DJ is on the air | The same as Anthropic above |
| Your iCloud (Apple) | Only when you turn on iCloud backup | Your library database, covers, artist photos and the music you choose, in Music Library's private folder in your own iCloud; never your keys |

Downloading artist and album info can be turned off in **Settings ▸ General**, and looking up library CDs in **Settings ▸
Local Library**.

## On the iPhone and Apple Watch

The iPhone keeps its music and its copy of the library on the phone, left out of the iPhone's own backups to iCloud. It
talks to:

- **Your paired Mac**, over your local network, encrypted with a key the two exchange when pairing. While the Mac app
  runs it listens on the local network for its paired phones (macOS may ask to allow incoming connections).
- **Your iCloud**, when your Mac backs up there and **Use iCloud** is on: the phone reads the library, covers and the
  songs you download from your Mac's backup, and writes its plays, likes and Download / Remove requests there for the
  Mac. It's your own iCloud, stored by Apple; the developer can't see it.
- **Last.fm**, if you connect it.
- **Ticketmaster and JamBase**, for concerts on artist pages, only if the Mac has keys for them.
- **Anthropic** (or **OpenRouter**, with an OpenRouter model), while the Radio DJ is on the air, only if the Mac handed
  over a key. Photos you take or pick for the DJ go only there, without their location; the app asks for the camera the first time you take one.
- **Apple's iTunes Search**, for previews of songs the DJ mentions and of an album's songs in the Shop, and to find an
  album or copy page's album on Apple Music when you open it: the album's name, artist and barcode.
- **Discogs and eBay**, only when you look something up in the Shop, refresh your Buy List's prices or open a CD's or
  record's page (for what it's worth, at most once a day, from Discogs only): the album's names or the barcode you typed or scanned. Discogs is asked with the token your Mac hands over (in the keychain; nothing is read from Discogs without it) and also reads your Discogs collection;
  signed in to eBay (optional), eBay gets its own cookies, never your password through the app. Recent finds stay on
  the phone. The camera is used for barcodes only while the scanner is open; barcode images aren't kept or sent.

The widgets and the watch get a small summary (stats, recent additions to your physical collection, the song playing and
a few covers) kept on the phone and sent to your paired watch, which also gets an index of your labeled CDs and records
(titles, artists, years and label numbers) for Find by Label.

The App Store privacy label lists listening data (sent to Last.fm when you connect it) and coarse location (the area
searched for concerts).
