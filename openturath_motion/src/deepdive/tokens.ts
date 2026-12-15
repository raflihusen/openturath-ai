import { loadFont } from "@remotion/fonts";
import { Easing, staticFile } from "remotion";

/**
 * OpenTurath AI — Product Deep-Dive Demo (9:16 Vertikal, 1080×1920, 60fps)
 * 100% setia pada bahasa desain Monochrome Editorial — The Quiet Islamic Scholar.
 * Tanpa aksen warna emas/oranye/biru/neon. Murni obsidian, kertas, tinta, dan ruang.
 */

export const FPS = 60;
export const WIDTH = 1080;
export const HEIGHT = 1920;

// 120 BPM: 1 beat = 30 frames (0.50s), 1 bar = 120 frames (2.00s)
// Total: 28 bars = 56.0s = 3360 frames
export const ACTS = {
  act1: { from: 0, duration: 360 },      // 0.0–6.0s   (3 bars)  Cold Open: 4-Part Logo & Premise
  act2: { from: 360, duration: 600 },    // 6.0–16.0s  (5 bars)  AI Umum vs OpenTurath AI (q001)
  act3: { from: 960, duration: 600 },    // 16.0–26.0s (5 bars)  Macro Ibarah LotusHusen + Slider + Salin
  act4: { from: 1560, duration: 600 },   // 26.0–36.0s (5 bars)  5 Tab Desktop Aktif Bersamaan (0ms)
  act5: { from: 2160, duration: 600 },   // 36.0–46.0s (5 bars)  Fikih Tahawwulat 5 AI + Pop-Up YouTube
  act6: { from: 2760, duration: 360 },   // 46.0–52.0s (3 bars)  Multi-Platform 4 Perangkat & Skala
  act7: { from: 3120, duration: 240 },   // 52.0–56.0s (2 bars)  Monograph Finale & CTA
} as const;

export const TOTAL_FRAMES = 3360;

// Safe Zone untuk Instagram Reels / TikTok / YouTube Shorts (1080×1920)
export const SAFE = {
  top: 156,
  bottom: 240,
  x: 64,
} as const;

export const OT = {
  // Light — Parchment Editorial
  paper: "#F6F6F6",
  white: "#FFFFFF",
  subtle: "#EDEDED",
  subtleHover: "#E5E5E5",
  ink: "#121317",
  inkBody: "#171717",
  inkMuted: "#55575D",
  inkTertiary: "#767880",
  borderLight: "#DEDEDE",
  borderSubtle: "#EBEBEB",
  borderStrong: "#6B6D75",

  // Dark — Obsidian Editorial
  obsidian: "#09090B",
  obsidianCanvas: "#111113",
  obsidianCard: "#18181B",
  obsidianElevated: "#202024",
  obsidianHigh: "#2A2A30",
  obsidianBorder: "rgba(250, 250, 250, 0.11)",
  obsidianBorderStrong: "rgba(250, 250, 250, 0.24)",
  obsidianRim: "rgba(255, 255, 255, 0.22)",
  lightText: "#FAFAFA",
  lightMuted: "#A1A1AA",
  lightSubtle: "#71717A",
} as const;

export const FONT = {
  display: "OTOutfit",
  serif: "OTNewsreader",
  body: "OTSourceSans",
  arabic: "OTLotusHusen",
  arabicNaskh: "OTScheherazade",
  arabicUi: "OTCairo",
} as const;

export const CLAMP = {
  extrapolateLeft: "clamp" as const,
  extrapolateRight: "clamp" as const,
};

// Kurva gerak khas OpenTurath & Apple Keynote (tenang, presisi, tanpa jitter)
export const EASE_OUT = Easing.bezier(0.16, 1, 0.3, 1);
export const EASE_QUART = Easing.bezier(0.22, 1, 0.36, 1);
export const EASE_IN_OUT = Easing.bezier(0.65, 0, 0.35, 1);
export const EASE_SPRING = Easing.bezier(0.34, 1.24, 0.64, 1);

// Muat seluruh font asli produksi Desember 2026 via @remotion/fonts
export const fontsReady = Promise.all([
  loadFont({ family: FONT.display, url: staticFile("fonts/NativeOutfit.ttf"), weight: "400" }),
  loadFont({ family: FONT.display, url: staticFile("fonts/NativeOutfit-600.ttf"), weight: "600" }),
  loadFont({ family: FONT.display, url: staticFile("fonts/NativeOutfit-700.ttf"), weight: "700" }),
  loadFont({ family: FONT.serif, url: staticFile("fonts/NativeNewsreader-400.ttf"), weight: "400" }),
  loadFont({ family: FONT.serif, url: staticFile("fonts/NativeNewsreader.ttf"), weight: "600" }),
  loadFont({ family: FONT.body, url: staticFile("fonts/SourceSans3-Regular.ttf"), weight: "400" }),
  loadFont({ family: FONT.body, url: staticFile("fonts/SourceSans3-Italic.ttf"), weight: "400", style: "italic" }),
  loadFont({ family: FONT.body, url: staticFile("fonts/SourceSans3-SemiBold.ttf"), weight: "600" }),
  loadFont({ family: FONT.arabic, url: staticFile("fonts/LotusHusenApp-Regular.ttf"), weight: "400" }),
  loadFont({ family: FONT.arabic, url: staticFile("fonts/LotusHusenApp-Bold.ttf"), weight: "700" }),
  loadFont({ family: FONT.arabicNaskh, url: staticFile("fonts/NativeArabic.ttf"), weight: "400" }),
  loadFont({ family: FONT.arabicNaskh, url: staticFile("fonts/NativeArabic-700.ttf"), weight: "700" }),
  loadFont({ family: FONT.arabicUi, url: staticFile("fonts/Cairo-600.ttf"), weight: "600" }),
  loadFont({ family: FONT.arabicUi, url: staticFile("fonts/Cairo-700.ttf"), weight: "700" }),
]);

/** Data otentik langsung dari evaluation.json, evidence.json, & metadata produksi */
export const REAL_DATA = {
  questionQ001:
    "Bagaimana mazhab Syafi'i menjelaskan hukum bersentuhan kulit non-mahram dalam wudhu?",
  aiUmumSummary:
    "Dalam mazhab Syafi'i, bersentuhan kulit antara laki-laki dan perempuan bukan mahram umumnya membatalkan wudhu, meskipun sebagian ulama berbeda pendapat...",
  otLayers: [
    { book: "الأم", author: "Imam asy-Syafi'i (w. 204 H)", loc: "ج١، ص٢٩–٣٠", role: "Dalil Induk" },
    { book: "المجموع شرح المهذب", author: "Imam an-Nawawi (w. 676 H)", loc: "ج٢، ص٢٦", role: "Mu'tamad" },
    { book: "فتح الوهاب", author: "Zakariya al-Anshari (w. 926 H)", loc: "ج١، ص١٠", role: "Definisi Basyarah" },
    { book: "مختصر تحفة المحتاج", author: "Ibnu Hajar al-Haitami (w. 974 H)", loc: "ج١، ص٦٩", role: "Tarjih Muta'akhkhirin" },
    { book: "حاشية البجيرمي", author: "al-Bujairimi (w. 1221 H)", loc: "ج١، ص٢١٠", role: "5 Syarat (Dhawabith)" },
  ],
  macroIbarah: {
    lead: "Sebagaimana ditegaskan oleh Al-Imam an-Nawawi mengenai kaidah batalnya wudhu saat bertemunya dua kulit secara mutlak:",
    arabic:
      "«إِذَا الْتَقَتْ بَشَرَتَا رَجُلٍ وَامْرَأَةٍ أَجْنَبِيَّةٍ تُشْتَهَى انْتَقَضَ وُضُوءُ اللَّامِسِ مِنْهُمَا سَوَاءٌ كَانَ اللَّمْسُ بِشَهْوَةٍ أَمْ لَا، وَسَوَاءٌ قَصَدَ ذَلِكَ أَمْ حَصَلَ سَهْوًا أَوِ اتِّفَاقًا»",
    sourceBook: "المجموع شرح المهذب — الإمام النووي",
    sourceLoc: "ج٢، ص٢٦",
  },
  desktopTabs: [
    {
      id: "syafii",
      label: "Fikih Syafi'i",
      arabic: "الفقه الشافعي",
      books: "104 kitab · 56 juta kata",
      bookTitle: "المجموع شرح المهذب · ج٢، ص٢٦",
      heading: "Syarat Batal Wudhu — Iltiqa' al-Basyaratain",
      summary: "Batal mutlak bagi penyentuh (al-lamis) & yang disentuh (al-malmus) jika memenuhi lima dhawabith tanpa penghalang.",
      ibarah: "«وَاعْلَمْ أَنَّ اللَّمْسَ نَاقِضٌ بِشُرُوطٍ خَمْسَةٍ: أَحَدُهَا أَنْ يَكُونَ بَيْنَ مُخْتَلِفَيْنِ، ثَانِيهَا بِالْبَشَرَةِ دُونَ الشَّعْرِ وَالسِّنِّ وَالظُّفُرِ»",
      source: "حاشية البجيرمي على الخطيب · ج١، ص٢١٠",
    },
    {
      id: "hanafi",
      label: "Fikih Hanafi",
      arabic: "الفقه الحنفي",
      books: "82 kitab · 33,5 juta kata",
      bookTitle: "الهداية في شرح بداية المبتدي · ج١، ص٢٤",
      heading: "Perbandingan Kaidah Sentuhan dalam Mazhab Hanafi",
      summary: "Sentuhan kulit semata tanpa junub atau keluarnya cairan tidak membatalkan wudhu; makna al-mulamasah diarahkan pada jima'.",
      ibarah: "«وَلَا يَنْتَقِضُ الْوُضُوءُ بِمَسِّ الْمَرْأَةِ مُطْلَقًا، وَالْمُرَادُ بِالْمُلَامَسَةِ فِي الْآيَةِ الْجِمَاعُ عَلَى الْمَشْهُورِ عِنْدَنَا»",
      source: "الهداية للمرغيناني · كتاب الطهارات",
    },
    {
      id: "hadits",
      label: "Hadis",
      arabic: "الحديث الشريف",
      books: "1.138 kitab · 71,2 juta kata",
      bookTitle: "صحيح مسلم بشرح النووي · كتاب الحيض",
      heading: "Riwayat Sentuhan Nabi ﷺ dalam Shalat Malam",
      summary: "Menghimpun jalur riwayat Sayyidah Aisyah r.a. beserta penjelasan para syarih tentang kehati-hatian takwil penghalang.",
      ibarah: "«فَقَدْتُ رَسُولَ اللَّهِ ﷺ لَيْلَةً مِنَ الْفِرَاشِ فَالْتَمَسْتُهُ فَوَقَعَتْ يَدِي عَلَى بَطْنِ قَدَمَيْهِ وَهُوَ فِي الْمَسْجِدِ»",
      source: "صحيح مسلم · رقم ٤٨٦ · شرح النووي",
    },
    {
      id: "ushul",
      label: "Usul Fikih",
      arabic: "أصول الفقه",
      books: "180 kitab · 25,3 juta kata",
      bookTitle: "المستصفى من علم الأصول · الإمام الغزالي",
      heading: "Kaidah Hakikat vs Majaz pada Lafaz Al-Lams",
      summary: "Asal suatu lafaz dibawa kepada makna hakiki (sentuhan kulit) kecuali terdapat qarinah syar'i yang mengalihkannya ke majaz.",
      ibarah: "«الْأَصْلُ فِي الْكَلَامِ الْحَقِيقَةُ، وَلَا يُصَارُ إِلَى الْمَجَازِ إِلَّا بِقَرِينَةٍ صَارِفَةٍ عَنِ الظَّاهِرِ»",
      source: "المستصفى · باب الحقيقة والمجاز",
    },
    {
      id: "tafsir",
      label: "Tafsir",
      arabic: "التفسير وعلوم القرآن",
      books: "274 kitab · 113,9 juta kata",
      bookTitle: "جامع البيان (تفسير الطبري) · النساء: ٤٣",
      heading: "Qira'at «لَامَسْتُمْ» dan «لَمَسْتُمْ» di Surah An-Nisa: 43",
      summary: "Memaparkan riwayat Ibnu Umar & Ibnu Abbas r.a. secara utuh mengenai variasi qira'at dan implikasi tafsirnya.",
      ibarah: "«اخْتَلَفَ أَهْلُ التَّأْوِيلِ فِي مَعْنَى قَوْلِهِ تَعَالَى ﴿أَوْ لَامَسْتُمُ النِّسَاءَ﴾ فَقَالَ ابْنُ عُمَرَ: هُوَ الْجَسُّ بِالْيَدِ»",
      source: "تفسير الطبري · ج٨، ص٣٩٤",
    },
  ],
  tahawwulatAgents: [
    { id: "muhaqqiq", name: "Al-Muhaqqiq", ar: "المحقق", role: "Matan & Ibarah" },
    { id: "bayan", name: "Al-Bayan", ar: "البيان", role: "Konsep & Istilah" },
    { id: "mukhtabir", name: "Al-Mukhtabir", ar: "المختبر", role: "Uji Pemahaman" },
    { id: "habib", name: "Al-Habib", ar: "الحبيب", role: "Arsip 4.600+ Ceramah" },
    { id: "khatib", name: "Al-Khatib", ar: "الخطيب", role: "Dakwah & Khutbah" },
  ],
  tahawwulatIbarah:
    "«هُوَ الْفَهْمُ الشَّرْعِيُّ لِمَا يَقْضِي اللَّهُ وَيُدَبِّرُ فِي الْعَالَمِ الْأَزَلِيِّ، وَمَا جَرَى وَيَجْرِي مِنْ سُنَنِ التَّغَيُّرَاتِ وَالْمُتَغَيِّرَاتِ...»",
  tahawwulatLecture: {
    title: "شرح النبذة الصغرى — الركن الرابع وسنة المواقف",
    speaker: "Al-Habib Abu Bakar al-'Adni bin Ali al-Masyhur",
    timestamp: "14:22",
    duration: "48:15",
    shortUrl: "youtu.be/tahawwulat · 14:22",
  },
} as const;
