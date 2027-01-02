# What2Eat

What2Eat is a Flutter app that helps you quickly decide what to eat. Save your favorite dishes and swipe through your personal food stack to make a decision.

<img src="assets/readme/Bild1.png" width="400" />

---

## ✨ Features

- 📋 Add & edit dishes in a clean, Material 3 bottom sheet with image preview (including quick remove/replace), tags, search & rich descriptions supporting `#` / `##` / `###` headings, `-` / `*` bullet lists, `*bold*` / `_italic_` emphasis, and clickable links
- 🖼️ Inline **Bild hinzufügen** gallery sheet: browse recent gallery photos directly in a 4-column grid, with **Foto aufnehmen** and **Rezept scannen** quick actions right at the top
- 📸 Scan recipes from camera or directly from the inline gallery via **Google ML Kit** text recognition and append to the dish description
- 🔗 Import recipes directly from **URLs** (`schema.org/Recipe` JSON-LD, Microdata & OpenGraph fallback, plus automatic in-app browser fallback for bot-protected/JS-rendered sites like REWE) via the top-right import button in the description box (auto-fills empty title, downloads & caches the recipe image locally, and formats ingredients, steps, and source link)
- 🏷️ Smart 3-state tag filtering across Dishes & Swipe: tap once to include a tag (green, showing only tags that can narrow down further), tap a second time to exclude dishes with that tag (red, showing only tags of remaining dishes), and tap a third time (or **Alle**) to reset; scroll horizontally or tap the right-hand arrow button to expand tags into a multi-line view
- 🔄 Swipe-based decision system with always-accessible tag filters (even when no dishes match or the stack ends), swipe up or optionally left to skip, swipe right to bookmark with Tinder-style animations, plus an AppBar shuffle button to randomize the swipe stack
- 🔖 Save & unsave favorite picks via swipe right, the bookmark icon in dish details, or **long-press multi-select** on the Dishes page (bulk save/unsave, assign new or existing tags, or delete multiple dishes at once); filterable via the bookmark button with count badge next to Search in the Dishes AppBar (combinable with tags & search, dismissible via system back swipe, or clear all via **Gespeicherte Liste leeren**)
- 📅 Weekly & monthly meal planner: schedule dishes directly from dish details, the back of swipe cards, or inside the Planner tab (multiple dishes per day supported; unplanned days in the weekly view collapse into compact, greyed-out single-line rows)
- 🛒 Automatic **weekly shopping list** directly below the week planner: parses ingredients from planned dishes' descriptions (`Zutaten` section), merges matching quantities, lets you check off items (persisted per week), and copy the list to the clipboard
- ❤️ Flip cards to view more details
- ♻️ Reset the stack anytime & go back to previous dishes
- 💾 Export & restore backups (including images, saved state, and meal plan)
- 🌙 Light & Dark mode support

---

## 📱 Screens

- **Dishes**: Overview of all saved meals with hyphenated card titles, AppBar bookmark filter & search, tags, redesigned add/edit dish sheet with inline gallery picker, and full-height dish details (image bookmark overlay, direct edit button next to the description, title overflow menu for edit/delete, and full-width schedule button)  
- **Swipe**: Interactive decision-making via swipe gestures (bookmark right, skip up / optional left, previous down), AppBar shuffle button, and scheduling from the card back  
- **Planer**: Weekly and monthly calendar view to plan and manage meals per day  
- **Settings** *(top-right gear icon on Swipe & Planer)*: Grouped settings cards for theme selection, skip swipe direction dropdown (**Nach links**, **Nach oben**, or **Beides**), **offline URL image caching** toggle (including one-tap download for existing uncached URL images), backup/restore, and app stats  

---

## 🛠️ Tech Stack

- Flutter  
- Dart  
- SharedPreferences (local storage)  
- Photo Manager & Image Picker (inline gallery grid & camera)  
- Google ML Kit Text Recognition (on-device recipe OCR)  

---

## 📲 Download (Android)

Download the latest signed Android APK directly from the [GitHub Releases](https://github.com/fohmij/what2eat/releases/latest) page to install or update the app on your phone.

---

## 🚀 Installation (Development)

```bash
git clone https://github.com/fohmij/what2eat.git
cd what2eat
flutter pub get
flutter run
```