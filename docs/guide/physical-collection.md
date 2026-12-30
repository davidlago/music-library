# Physical Collection

Your **Physical Collection** is everything on your shelf: the CDs you've ripped and the ones you haven't, and records
you may never digitize. Each one is an item with its own page, whether or not any of its music is in your digital
collection. Albums you bought as downloads are things you own too; they're listed with your music files under
**Downloads** in the Digital Collection.

![The Shelf: CDs in their jewel cases and records in their sleeves, each with its label number, and the Go to field](../screenshots/collection.png)

## The Shelf

The sidebar's **Collection** section starts with:

- **Shelf**: every CD and record.
- **CDs** and **Vinyl**: one medium each.
- **To Digitize**: the CDs and records with no digital copy yet (shown while there are any).

Show them as covers (each CD in its jewel case, each record in its sleeve) or as a list with the toolbar's layout
buttons. **Sort By** orders them by label (in sections of a hundred), artist, title, release year, date bought, price
or date added. The filter field takes the [collection search keys](search.md#collection-keys), such as `own:vinyl`,
`ripped:no` or `bought:2024`. **Go to** jumps to a label: pick CD or Vinyl and type the number.

The counts above the shelf ("44 CDs · 5 vinyl · 3 to digitize") are buttons that filter it, and **Label Check** lists
the free numbers and any duplicates in each series.

## Label numbers

CDs and records each have their own label series, both starting at 1 (up to 9,999,999). Number the cases on your shelf
the same way and you can always find one.

- On a cover, the number sits on a white strip across the top of a jewel case's hinge, or down the same edge of a
  record's sleeve. The sticker shows just the number; the case or sleeve tells you the series.
- In text, a label is always written with its series: **CD #12** and **Vinyl #12** are different things.
- When you add something, the next free number in its series is suggested. A number already taken in the same series
  is refused, with the next and the first free numbers offered instead.
- Hover a sticker or a badge for what it means (on the iPhone, press and hold it).

Covers carry a few badges:

| Badge | Means |
|---|---|
| A waveform with a slash | Not digitized yet: no digital copy of this CD or record |
| A dollar sign | You own it as a download |
| Two arrows | Not in your collection (an album you borrowed, for instance) |

## Adding to your collection

**Add to Physical Collection…** (⇧⌘N, in the **File** and **Physical Collection** menus, or the Shelf's **+**) asks for
the medium (**CD**, **Vinyl** or **Download**), then the barcode on the case, a few words of the album and artist, or
the catalog number. It lists the matching editions on MusicBrainz with their year, country, record label, catalog
number, format and barcode, and their covers. Pick yours, check the label number, the purchase date and the price,
and **Add**.

**Search: MusicBrainz | Discogs** above the search field switches to [Discogs](https://www.discogs.com), which often
lists records (and CDs) MusicBrainz doesn't; a MusicBrainz search that finds nothing offers **Search Discogs** too. It
searches the same ways (barcode, words, catalog number), and you can also paste the link of a Discogs release page
(`https://www.discogs.com/release/…`), whichever is picked. Discogs shows no covers in its results: the cover, the
barcode and the track count arrive once you pick an edition. The copy remembers its Discogs release, and its page and
[Digitize Vinyl](digitizing-vinyl.md) take the track list from it, sides and all ("A1", "B2"). Adding a copy downloads
its album info and track list right away (unless downloading info is off in **Settings ▸ General**); a page still
without one has an **Update Album Info** button under **Tracks**, as well as the ↻ button in the toolbar.

Discogs needs your Discogs account for this: since December 2026 it answers nothing without one. Generate a personal
access token in your Discogs settings (**Developers ▸ Generate new token**) and paste it in **Settings ▸ Discogs**, the
same token [Sync to Discogs](#sync-to-discogs) and the [Shop](shop.md#discogs-account) use. Without it a Discogs search
says so, with a button that opens Settings; once you've connected, it searches again by itself. The same goes for
**Discogs' Runouts…** and the track lists of copies found on Discogs. If Discogs says it's busy, try again a minute
later.

- **Add & Next** (⌥⌘↩) keeps the sheet open for the next one. With a USB barcode scanner, cataloging a stack is one scan
  and Return per CD.
- Something neither site lists can be entered by hand ("Not on MusicBrainz? Enter it yourself").
- **Change Edition…** on a copy's page searches the same way, MusicBrainz or Discogs.
- Albums already in your digital collection can be added from their page (**Your Copies ▸ Add a Copy**), from the Albums
  grid's context menu (**I Own This ▸ As CD/As Vinyl/As Download**), or many at once with **Physical Collection ▸ Add
  Albums You Own…**, numbered in the order shown.
- [Local Library CDs](local-library.md) and [Shop](shop.md) say when you already have a CD ("In your
  physical collection: CD #142") and have **I Own This** to add it.

## Importing from Music Collector

**Physical Collection ▸ Import from Music Collector…** (also in the Shelf's **Add** menu) adds the CDs and records filed
in Collectorz.com's Music Collector for Windows. Copy its `.muc` file to the Mac (it's in the Music Collector folder in
the PC's Documents) and choose it, or drop it on the window. Before anything is added, you see what's in it:

- **Shelf Labels.** Many people keep the label on the case in Music Collector's Cat Number field. The import lists each
  kind of label it finds, with how many there are and their numbers, and you choose what's added to each. CDs and vinyl
  have one series each here, so with `LP`, `OR` and `VA` labels you might leave `LP` as it is, add 10,000 to `OR` and
  20,000 to `VA`: `OR 1` is then Vinyl #10,001. Untick a kind to import it without labels. If the field holds the
  record company's catalog numbers instead, turn off **The Cat Number field has my shelf labels**.
- **Join the discs of a set that have the same label.** "Gold (CD 1)" and "Gold (CD 2)" become one item with two discs.
- **Import what each one cost.** Prices are taken as they are, in your Mac's currency.

Songs that are files on the PC are left out, and so are the program's own cover pictures, which aren't in the file.

Each album comes with its songs as they're filed, with their notes and chart positions (a field people often add in Music
Collector: "1 USA - 10 UK 1965"), and its genres, rating, full release date and notes.

Nothing you've filled in changes. A label number that something of yours has isn't given to a second item: the
imported one gets no label, and the number goes in its notes. Importing the same file again adds only
what's new in it, and fills in what's still blank on the albums it added before; their covers, editions and everything you've
changed stay as they are.

Afterwards the albums are looked up on MusicBrainz by barcode, by the disc's track lengths, then by artist and title,
and on Discogs too once [it's connected](#sync-to-discogs). Each one found gets its cover, properly written names, and
whatever was blank; when only the album is certain, not the pressing, the edition's details stay blank for you to pick with
**Change Edition…**. A few thousand albums take an hour or two. The Shelf shows how far it is, with **Pause** and **Continue**, and
it goes on the next time you open the app. To look up again what wasn't found, open **Import from Music Collector…**.

> The `.muc` format isn't documented, so only the version this was made for (Music Collector's file version 340) is known to
> work. Another one is refused rather than imported wrongly.

## Finding missing covers

When some CDs or records have no cover, **Find Missing Covers** at the top of the Shelf (also in the **Physical Collection**
menu) looks for them on Discogs, which lists far more records than MusicBrainz. It needs
[your Discogs account](#sync-to-discogs) and works in the background: the Shelf shows how far it is, with **Pause**, and it
goes on the next time you open the app. Several hundred albums can take an hour or more, since Discogs limits how much can be
asked per minute.

Album names repeat, so a cover is only taken when the release's songs match yours too. It may be another pressing with the
same album. Only the cover is filled in: nothing else changes, and a cover that's already there is never replaced.

To pick one yourself, set **Show ▸ No Cover** in the toolbar to see what's left, open the album and choose **Change Cover…**.

## Ripping, digitizing and linking

A CD or record doesn't need any music in your digital collection, but when there is some, the item links to it.

- **Insert a CD** and its page says which item it is ("This is CD #37 in your physical collection, not ripped yet") or
  offers to add it with the next label. The rip is linked to the item as soon as its first track is imported, so a
  cancelled rip leaves it marked not ripped. See [Ripping CDs](ripping-cds.md).
- **Catalog Without Ripping** on the CD page adds the disc with its cover and ejects it, for the discs you only want on
  the list.
- **Digitize…** on a record's page records it from your turntable. See [Digitizing vinyl](digitizing-vinyl.md).
- **Import Files…** (a CD) and **Import a Transfer…** (a record) import files you ripped or digitized elsewhere as its
  digital copy, matching each file to one of its tracks. See
  [Files for a CD or record you own](importing.md#files-for-a-cd-or-record-you-own). The Import page can also mark any
  files as the digital copy of a CD or record (see [Importing music](importing.md#your-collection)).
- **Link Digital Copy…** links an item to an album already in your digital collection.

Removing an album from your digital collection keeps its items: they keep the album's cover and are marked not ripped.

**Settings ▸ General ▸ Physical Collection** has two switches: **Ask whether a CD is yours when it's inserted** (off: a
CD you rip is added to your collection unless you say otherwise) and **Eject after cataloging** (on).

## Item pages

Click any CD or record to open its page.

![The item page for The Köln Concert on Vinyl #2: its sleeve, the record's sides and songs, its digital copy and what it's worth](../screenshots/collection-item.png)

- The case or sleeve with its label, and the release: record label, catalog number, country, format.
- **Open in Apple Music** opens the album in the Music app, ready to play even before you've ripped or digitized it (see
  [Apple Music](albums-and-artists.md#apple-music)).
- **‹ Previous on Shelf** and **Next on Shelf ›** (⌘[ and ⌘]) walk along the shelf.
- **Spin This** scrobbles the CD or record to Last.fm when you play it on your own turntable or CD player, as it plays
  or after you've listened (see [Spin This](playback.md#spin-this-cds-and-records-you-play-yourself)).
- **Digital Copy** says whether it's digitized (and from which copy), partly ripped, not ripped yet, or no longer in
  your digital collection, and offers what fits: **Rip Now** when the CD is in a drive, **Digitize…** or **Digitize the
  Rest…** for a record, **Import Files…** or **Import a Transfer…**, **Link…**, **Rip Again**.
- **Play Samples** (Mac), when nothing of it is digitized: a 30-second sample of each song from Apple Music, one after
  another in the player, with no subscription. **Queue** plays them next or after what's in the queue. See
  [samples](playback.md#samples-from-apple-music).
- **Tracks**: the release's track list, a record's with its sides; songs not in your digital collection are dimmed, and on
  the Mac each has a play button for its sample.
  On a compilation, who sings each song is under its title; click a name for their Music DNA (on the Mac).
  Under a song is where it charted, when that's filed ("#1 US · #10 UK (1965)"), and its note. **Chart Positions…** adds or
  changes them (see [below](#chart-positions)).
- **Your Copy**: medium, label number, date bought, price paid, notes, your rating (1 to 10), your own genres (shown before
  the ones found on the internet), release date, [condition and runouts](#pressing-and-condition),
  edition and cover, all edited in place. A new cover can go to the digital album too.
- **What It's Worth**: see [below](#what-its-worth).
- **Your Other Copies**, and the album's description, reviews and links.
- The **…** menu has **Change Cover…** (covers from [Discogs and the Cover Art Archive](albums-and-artists.md#covers), or your own image), **Link Digital Copy…**, the queue and export items, **Digitize This Record…**,
  **Shop for This CD** (or **Shop for This Record**) and **Remove from Physical Collection…**.

An album page lists **Your Copies** (CDs, records and downloads), with what the album has cost you per play.

### Chart positions

Keep where an album's songs charted, on the Mac:

- **When you add a CD or record**, click **Add Chart Positions…** next to **Charts** in Add to Physical Collection. The
  edition's track list comes up to fill in, and what you enter is saved when you add it.
- **For one you have**, click **Chart Positions…** beside **Tracks** on its page (or its album's page).
- **For one song**, right-click it ▸ **Chart Positions and Note…**.

Each song has its highest place in the US and in the UK, the year, and a note. **Other charts** takes any other, with its
place and year: `1 Country 1978`. Tab goes from field to field. Leave songs that didn't chart blank. For an album with no
track list, or a song missing from it, **Add Song** adds a line to name yourself.

**The app can look them up too.** The ↻ button at the top of a CD's or record's page (**Update Album Info**) also finds
where its songs charted, in the singles tables of the artists' Wikipedia pages: US Hot 100 and UK places, with the year.

- **What's missing is filled in**: songs with nothing filed, or a UK place next to the US one you had. A line under
  **Tracks** says how many, with a link to where they're from.
- **Nothing of yours is replaced without asking.** When Wikipedia has another place for a song, or yours is dated before the
  song came out, you see both, and only the songs you tick change. **Keep Mine** leaves them all.
- **Later live versions don't count.** A live single that came out years after the album isn't the recording on it.
- **Check it** under each difference opens where the position can be verified: what Wikipedia cites (mostly
  **Official Charts** for the UK and **Billboard** for the US), the song's own article, and the song's row in the Wikipedia
  table, with the name of the column to look in. Billboard's site may ask for a subscription.
  Wikipedia gives the year a single first came out, and its best place ever: "No Woman, No Cry" is #8 in 1975 there, but it
  reached #22 in 1975 and #8 when it came out again in 1981. Yours may be right for its year.
- **Other charts and notes stay as they are.** Live versions and flip sides aren't given the hit's place, and songs that
  aren't in those tables are left blank, so an empty song may still have charted.
- A compilation is looked up artist by artist, about two seconds each.

[Insights ▸ Charts](insights.md#charts) shows all of them together, and [search](search.md) finds them: `chart:1`,
`chart:uk<=10`, `chart:none`.

### Pressing and condition

Two copies of the same edition can be different pressings, and a copy's condition matters as much for what it's worth.
A CD's or record's **Your Copy** has:

- **Condition**: a grade for the record (or disc) and one for the sleeve (or case), on the Goldmine scale Discogs and
  most sellers use: **M** (Mint), **NM** (Near Mint), **VG+**, **VG**, **G+**, **G**, **F** (Fair) and **P** (Poor). A
  sleeve can also be **Generic**, **Not graded** or **No cover**.
- **Runouts**: the codes etched or stamped in the dead wax between the last track and the label (on a CD, the ring
  around the centre hole), one field per side: **Side A** and **Side B** for a record (**Side C** and **Side D** for a
  second record, and so on, from **Discs**), one per disc for a CD. Discogs lists them for each pressing, so they're
  what tells yours apart. Type them as they read on your copy.

When you pick an edition from Discogs (in Add to Collection or **Change Edition…**), its runouts, barcodes and the plant
that pressed it show beside it: compare them with your copy before you pick. In Add to Collection, each runout has a
**Use for** button that copies it to one of your copy's sides: it offers the side Discogs says it's on, and its menu
lists every side (Discogs often lists several variants of a side, so pick the one on yours). It replaces what that side
had, and you can edit it afterwards. For a copy with a Discogs edition, **Discogs' Runouts…** under the fields shows them
again, with the same buttons.

New to grading? The **?** next to the grades opens the **Grading Guide** (on the iPhone, **Grading Guide** on a copy's
page): how to grade, then each grade with what decides it and a drawing of the wear to look for, for a record, a CD and a
sleeve or case. On the Mac, click a grade in the guide to give it to your copy; switch to **Sleeve or case** to grade
that too. In short:
grade the record and the sleeve apart, under a bright light, and listen to a few minutes of each side; take the lower of
how it looks and how it sounds; and be strict: most played copies are VG+ or VG, and Mint usually means still sealed.

Search for them with `grade:` (`grade:vg+`, `grade:>=vg+`, `grade:<vg`, `grade:none`) and `runout:`.

### What it's worth

A CD's or record's page shows what your copy is worth on Discogs (eBay isn't used for it): Discogs' suggested price
for its pressing in its grade (the record's or disc's), or for a Very Good to Near Mint copy when it isn't graded.
Without suggested prices, the range of what that pressing has sold for on Discogs, low to high, with the median (what
the copy counts as worth) and the date of the last sale, as the Statistics on its Discogs page show them; if it has
never sold there, the cheapest copy of it for sale. The pressing is your copy's own Discogs release (yours, or the one
[Sync to Discogs](#sync-to-discogs) matched, else found by its barcode, catalog number, country and year), else the
album's most common pressing. All of it needs a Discogs token (Settings ▸ Discogs on the Mac, handed to your iPhone when
you sync): without one, or with one Discogs no longer accepts, the page says so and keeps the value it had.
Below it: how that compares with what you paid, the cheapest copy for sale on Discogs, how many people have and want
it, and Discogs' price guide for the album. It's checked again when you open the page and the price is more than a day
old, when you change the copy's grade, or with **Refresh**.

The values add up in the **Owned** pane of [Insights](insights.md#owned): **Collection Value**. On the Mac, **Update
Values** there prices every CD and record not priced in the last month the same way (two requests per copy when its
Discogs release is known, plus its Discogs page when there are no suggested prices), at the pace Discogs allows, in the
background. Values sync to the iPhone.

## Find by Label

**Find by Label** (⌘L, from anywhere) tells you what's at a label and what sits on either side of it, so you can go and
grab it.

![Find by Label on CD #14: Mystery Girl by Roy Orbison, ripped, between CD #13 and CD #15](../screenshots/find-by-label.png)

Choose CD or Vinyl and type the number. **↑** and **↓** step along the shelf, **⇥** switches series, **↩** opens the
item. Typing a label in the search field (`#142`, `cd 142`, `vinyl 12`) shows the item above the results too.

Find by Label is also on the iPhone's Collection tab, on the Apple Watch (even away from the phone) and in Siri: "Find
CD 12 in Music Library". See [iPhone app](iphone.md#physical) and [Widgets and Apple Watch](widgets-and-watch.md).

## Label Check

**Label Check** (at the top of the Shelf, and from a series in the Your Shelves panel of Insights' Owned pane) lists, for each series, the
range in use, the next number, the free numbers in between and any number used twice. Duplicates can come from older
versions of the app; they stay saveable, but a new duplicate is refused.

## Sync to Discogs

**Sync to Discogs…** (in the **Physical Collection** menu, and at the top of the Shelf once you're connected) adds your
CDs and records to your collection on [Discogs](https://www.discogs.com). It goes one way: Discogs gets a copy of your
shelf, and nothing there changes your collection here. Downloads aren't sent.

To connect, generate a personal access token in your Discogs settings (**Developers ▸ Generate new token**) and paste it
in **Settings ▸ Discogs**. Pick the folder new copies go in there (**Uncategorized** at first).

Each sync first finds every item's Discogs release. It uses the Discogs edition you picked when adding it, or the
Discogs link on its MusicBrainz release. Otherwise it searches Discogs with the item's barcode, catalog number, country
and year, filled in from its MusicBrainz release where the item doesn't have them: first by barcode, then among the
pressings of the album's Discogs master, then by catalog number, then by artist and title. The pressing that agrees on
the most of those is picked. When only the album could be found, not the pressing, the item is marked **Closest
edition** in the preview: open it on Discogs to check it's yours, or untick it and pick the edition with **Change
Edition…**. Each item is looked up once, so the first sync of a big collection takes a while and later ones are quick.
Then it reads your Discogs collection and shows what it would do:

- **Add to Discogs**, all ticked: items not there yet, items whose copy was removed on Discogs, and items whose edition
  you changed. Copies already on Discogs are matched to your items instead of being added twice, so the first sync
  doesn't duplicate a collection you started there.
- **Remove from Discogs**, none ticked: copies there that aren't in your collection here, copies of items you removed
  here, and the old edition of an item you changed. Nothing is removed unless you tick it; unticked copies stay.
- **Not Found on Discogs**: CDs and records with no release found. Pick their edition with **Change Edition…** (choose
  **Discogs** as the source) or add a barcode, and they're found on the next sync.

Your grades go along: **Update grades on N copies** (ticked) writes the grades set here into each copy's **Media
Condition** and **Sleeve Condition** on Discogs, for copies already there and copies being added. Only grades you've
entered are sent, and nothing there is ever cleared. If you renamed or removed those fields on Discogs, grades stay here
and the preview says so.

**Make Changes** adds and removes what's ticked, one at a time. Discogs takes 60 requests a minute, and each copy can
need up to three (adding it, then its two grades), so a big sync pauses now and then: the sheet says so and counts down
to when it carries on. If Discogs turns a request away, it's sent again after the wait Discogs asks for, so a sync of
any size goes through; it just takes longer. It can be stopped, even during a pause; what's done is kept. Copies of the
same edition are separate copies on Discogs too.

## Coming from an earlier version

The first time version 1.21 or later opens your library, every album you'd marked as owned becomes an item, with its
label number, purchase date and price: a CD on the Shelf, or a download under Downloads. Albums you bought songs from
appear as downloads too. Nothing you filed is lost or changed.

- Versions before 1.19 didn't record whether an album was a CD or a download, so albums marked owned with those versions
  read as CDs. Change the medium on the item's page if one was a download.
- iPhones on an older version of the app keep showing the CDs and downloads of the albums in your digital collection,
  but not your records.
- If you go back to an older version on the Mac, what you change there is picked up when you update again, except
  deleting an album's copy, which has to be done again. That older version doesn't see the label of a second CD of the
  same album, so it can suggest a number that's taken; **Label Check** finds it after updating.
