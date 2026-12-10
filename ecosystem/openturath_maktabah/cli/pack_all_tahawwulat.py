"""Ingestor & Packager Terenkripsi v2 untuk 44 Kitab Maktabah Fikih Tahawwulat.

Menjamin:
1. HANYA kitab pasangan langsung Word (.docx di Kitab Tahawwulat RAG) + PDF (/Users/apple/Documents/KITAB TAHAWWULAT).
2. Zero-Word-On-Client: stream `reflow` dan `search` mentah TIDAK pernah dimasukkan ke `.otbook` produksi.
   Pencarian offline memakai indeks HMAC-SHA256 terbutakan (`sse`), sedangkan teks bersih Word disimpan HANYA di `data/fts_vault.db` sisi server.
3. Setiap kitab memperoleh Daftar Isi (TOC) terkalibrasi + thumbnail sampul WEBP + PDF sampel 30 halaman.
"""
from __future__ import annotations

import argparse
import json
import secrets
import shutil
import sys
import unicodedata
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import pymupdf
from PIL import Image

from app.config import load_settings
from app.db import Database, utc_now_iso
from app.docx_corpus import (
    build_clean_word_search_pages,
    detect_printed_page_offset,
    extract_verified_toc,
    parse_word_pages,
    read_docx_paragraphs,
)
from app.fts_vault import ServerFtsVault
from app.otbook_crypto import (
    OTBOOK_V2,
    b64u_decode,
    build_kwic_shards_payload,
    build_otbook_container,
    build_sse_payload,
    encrypt_kek_secret,
)

WORD_ROOT = Path("/Users/apple/Downloads/Kitab Tahawwulat RAG")
PDF_ROOT = Path("/Users/apple/Documents/KITAB TAHAWWULAT")
REPO_ROOT = Path("/Users/apple/Downloads/ramadhan")

AUTHOR_AR_DEFAULT = "الحبيب أبو بكر العدني بن علي المشهور"
AUTHOR_ID_DEFAULT = "Al-Habib Abu Bakr al-'Adni ibn 'Ali al-Masyhur"

SERIES_TITLES = {
    "ushul_tahawwulat": ("Ushul Fikih Tahawwulat", "أصول فقه التحولات"),
    "syarah_manzumah": ("Syarah & Manzumah", "الشروح والمنظومات"),
    "dakwah_tarbiyah": ("Dakwah, Tarbiyah & Suluk", "الدعوة والتربية والسلوك"),
    "tarikh_marsad": ("Marsad, Sirah & Pemikiran", "المرصد النبوي والسيرة والفكر"),
}

SHORT_TITLES_MAP: dict[str, tuple[str, str]] = {
    "syarh_al_usus": ("شرح الأسس", "Syarh al-Usus"),
    "al_usus_wal_munthalaqat": ("الأسس والمنطلقات", "Al-Usus wa al-Munthalaqat"),
    "al_iqlid": ("الإقليد", "Al-Iqlid"),
    "an_nubdzah_as_sughra": ("النبذة الصغرى", "An-Nubdzah as-Sughra"),
    "al_watsiqah": ("الوثيقة", "Al-Watsiqah"),
    "dawair_al_iadah": ("دوائر الإعادة", "Dawa'ir al-I'adah"),
    "izhar_al_ilm_al_maknun": ("إظهار العلم المكنون", "Izhar al-'Ilm"),
    "al_masfufah_al_umm": ("المصفوفة الأم", "Al-Masfufah al-Umm"),
    "baina_yadai_ad_dajjal": ("بين يدي الدجال", "Baina Yadai ad-Dajjal"),
    "al_ihathah_wal_ihtiyath": ("الإحاطة والاحتياط", "Al-Ihathah wa al-Ihtiyath"),
    "al_utruhah": ("الأطروحة", "Al-Utruhah"),
    "at_talid_wat_tharif": ("التليد والطارف", "At-Talid wa at-Tharif"),
    "fash_al_aqiq": ("فص العقيق", "Fash al-'Aqiq"),
    "az_zaubaah_al_asifah": ("الزوبعة العاصفة", "Az-Zauba'ah al-'Ashifah"),
    "al_mahya_al_wadhih": ("المهيع الواضح", "Al-Mahya' al-Wadhih"),
    "al_wishaj_al_masruj": ("الوشاج المسروج", "Al-Wisyaj al-Masruj"),
    "al_rumuz_wal_ashabi": ("الرموز والأصابع", "Ar-Rumuz wa al-Ashabi'"),
    "al_idhah_wal_isyarah": ("الإيضاح والإشارة", "Al-Idhah wa al-Isyarah"),
    "at_tanshis_al_matsbut": ("التنصيص المثبوت", "At-Tanshish al-Matsbut"),
    "ihya_lughah_al_islam": ("إحياء لغة الإسلام", "Ihya' Lughah al-Islam"),
    "at_tabshirah_ad_dawiyyah": ("التبصرة الدعوية", "At-Tabshirah ad-Da'wiyyah"),
    "ihya_manhajiyah_an_namath": ("منهجية النمط الأوسط", "Manhajiyah an-Namath"),
    "al_hujaj_al_bayyinat": ("الحجج البينات", "Al-Hujaj al-Bayyinat"),
    "al_istiqdad_al_hatsitsah": ("الاستعداد الحثيثة", "Al-Isti'dad al-Hatsitsah"),
    "al_abniyah_al_fikriyah": ("الأبنية الفكرية", "Al-Abniyah al-Fikriyah"),
    "al_marji_at_tarbawi": ("المرجع التربوي", "Al-Marji' at-Tarbawi"),
    "al_munasharah_wal_muazarah": ("المناصرة والمؤازرة", "Al-Munasharah wa al-Mu'azarah"),
    "inqadz_ma_yumkin": ("إنقاذ ما يمكن", "Inqadz ma Yumkin"),
    "dalil_al_murid_as_salik": ("دليل المريد السالك", "Dalil al-Murid as-Salik"),
    "risalah_syakhshiyah": ("رسالة شخصية", "Risalah Syakhshiyah"),
    "salamah_ad_darain": ("سلامة الدارين", "Salamah ad-Darain"),
    "syurut_al_ittishaf": ("شروط الاتصاف", "Syurut al-Ittishaf"),
    "mabadi_as_suluk": ("مبادئ السلوك", "Mabadi' as-Suluk"),
    "manhaj_as_salamah": ("منهج السلامة", "Manhaj as-Salamah"),
    "nafkh_ar_ruh": ("نفخ الروح", "Nafkh ar-Ruh"),
    "at_takwin_al_adami": ("التكوين الآدمي", "At-Takwin al-Adami"),
    "al_marsad_an_nabawi_1": ("المرصد النبوي ١", "Al-Marsad an-Nabawi 1"),
    "al_marsad_an_nabawi_2": ("المرصد النبوي ٢", "Al-Marsad an-Nabawi 2"),
    "al_marsad_an_nabawi_3": ("المرصد النبوي ٣", "Al-Marsad an-Nabawi 3"),
    "al_marsad_an_nabawi_4": ("المرصد النبوي ٤", "Al-Marsad an-Nabawi 4"),
    "ash_shiddiq_al_akbar": ("الصديق الأكبر", "Ash-Shiddiq al-Akbar"),
    "al_mustasyriqun_wat_tanwiriyyun": ("المستشرقون والتنويريون", "Al-Mustasyriqun"),
    "al_muwajahah_as_safirah": ("المواجهة السافرة", "Al-Muwajahah as-Safirah"),
    "taqlib_al_ardh_al_khasyiah": ("تقليب الأرض الخاشعة", "Taqlib al-Ardh"),
}


@dataclass(frozen=True)
class BookSpec:
    book_id: str
    series_id: str
    docx_rel: str
    pdf_candidates: tuple[str, ...]
    title_ar: str
    title_id: str
    title_en: str
    is_free: bool = True
    price_idr: int = 0
    regular_price_idr: int = 0
    price_usd: float = 0.0
    sort_order: int = 100
    synopsis_ar: str = ""
    synopsis_id: str = ""
    txt_rel: str = ""


CATALOG_SPECS: list[BookSpec] = [
    # 1. Kitab Induk Berbayar Utama
    BookSpec(
        book_id="syarh_al_usus",
        series_id="ushul_tahawwulat",
        docx_rel="06_FIKIH_TAHAWWULAT/fikih tahawwulat/شرح الأسس والمنطلقات — طبعة دار المنهاج المنسقة.docx",
        pdf_candidates=(
            "/Users/apple/Downloads/Syarh_al-Usus_Darul_Minhaj_Final/شرح_الأسس_والمنطلقات_كامل_مع_الغلاف.pdf",
        ),
        title_ar="شرح الأسس والمنطلقات",
        title_id="Syarh al-Usus wa al-Munthalaqat",
        title_en="Explanation of al-Usus wa al-Munthalaqat",
        is_free=False,
        price_idr=99000,
        regular_price_idr=149000,
        price_usd=9.0,
        sort_order=1,
        synopsis_ar="تسعةٌ وثلاثون درسًا علميًّا مستفيضًا في شرح كتاب «الأسس والمنطلقات» في فقه التحولات، مع ٧٧٨ حاشيةً محقّقةً و١١ مخططًا توضيحيًّا وخمسة فهارس علمية.",
        synopsis_id="Tiga puluh sembilan pelajaran ilmiah mendalam yang mensyarah kitab al-Usus wa al-Munthalaqat dalam disiplin Fikih Tahawwulat, lengkap dengan 778 catatan kaki tahkik dan 5 indeks ilmiah.",
    ),
    # 2–44. 43 Kitab Matan, Syarah, Risalah & Marsad (Gratis / Akses Terbuka)
    BookSpec(
        book_id="al_usus_wal_munthalaqat",
        series_id="ushul_tahawwulat",
        docx_rel="Sudah/الأسس والمنطلقات.docx",
        txt_rel="Sudah_MD_v6/الأسس والمنطلقات.txt",
        pdf_candidates=("الأسس_والمنطلقات - 2015.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/الأسس والمنطلقات.pdf"),
        title_ar="الأسس والمنطلقات في تحليل غوامض المرحلة والمستجدات",
        title_id="Al-Usus wa al-Munthalaqat",
        title_en="Foundations & Starting Points in Fiqh al-Tahawwulat",
        sort_order=2,
        synopsis_ar="الكتاب الأمّ المؤسِّس لعلم فقه التحولات وقراءة سنن التغيير واستشراف المرحلة المعاصرة.",
        synopsis_id="Kitab induk pendiri disiplin Fikih Tahawwulat dan metodologi pembacaan hukum perubahan zaman.",
    ),
    BookSpec(
        book_id="al_iqlid",
        series_id="ushul_tahawwulat",
        docx_rel="Sudah/الاقليد.docx",
        txt_rel="Sudah_MD_v6/الاقليد.txt",
        pdf_candidates=("كتب الحبيب أبي بكر العدني بن علي المشهور/الإقليد.pdf", "٣_الإقليد.pdf"),
        title_ar="الإقليد في فتح أبواب العلوم الخمسة المرتبطة بفقه التحولات",
        title_id="Al-Iqlid (Lima Ilmu Fikih Tahawwulat)",
        title_en="Al-Iqlid: Opening the Five Sciences of Tahawwulat",
        sort_order=3,
        synopsis_id="Kunci pembuka lima cabang ilmu yang menyusun epistemologi Fikih Tahawwulat al-Talid.",
    ),
    BookSpec(
        book_id="an_nubdzah_as_sughra",
        series_id="ushul_tahawwulat",
        docx_rel="Sudah/النبذة الصغرى.docx",
        txt_rel="Sudah_MD_v6/النبذة الصغرى.txt",
        pdf_candidates=("النبذة_الصغرى_آخر_تحديث.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/النبذة الصغرى.pdf"),
        title_ar="النبذة الصغرى في معرفة علامات الساعة الكبرى والوسطى والصغرى",
        title_id="An-Nubdzah as-Sughra",
        title_en="Concise Treatise on Signs of the Hour",
        sort_order=4,
        synopsis_id="Ikhtisar ringkas dan sistematis mengenai pembagian tanda kiamat kecil, pertengahan, dan besar dalam manhaj Tahawwulat.",
    ),
    BookSpec(
        book_id="al_watsiqah",
        series_id="ushul_tahawwulat",
        docx_rel="Sudah/الوثيقة.docx",
        txt_rel="Sudah_MD_v6/الوثيقة.txt",
        pdf_candidates=("الوثيقة.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/وثيقة.pdf"),
        title_ar="الوثيقة في كشف المؤامرة لطمس الحقيقة النبوية",
        title_id="Al-Watsiqah",
        title_en="Al-Watsiqah: Guarding Prophetic Methodology",
        sort_order=5,
        synopsis_id="Dokumen pembelaan ilmiah atas manhaj madrasah kenabian dan pembacaan kritis terhadap konspirasi pergeseran konsep.",
    ),
    BookSpec(
        book_id="dawair_al_iadah",
        series_id="ushul_tahawwulat",
        docx_rel="Sudah/دوائر الإعادة.docx",
        txt_rel="Sudah_MD_v6/دوائر الإعادة.txt",
        pdf_candidates=("دوائر الاعادة مع الغلاف.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/دوائر الإعادة.pdf"),
        title_ar="دوائر الإعادة ومراتب الإفادة",
        title_id="Dawa'ir al-I'adah",
        title_en="Cycles of Renewal and Levels of Benefit",
        sort_order=6,
        synopsis_id="Memetakan lingkaran perulangan sejarah kenabian, siklus fitnah, dan tangga pengambilan ibrah.",
    ),
    BookSpec(
        book_id="izhar_al_ilm_al_maknun",
        series_id="ushul_tahawwulat",
        docx_rel="Sudah/إظهار العلم المكنون.docx",
        txt_rel="Sudah_MD_v6/إظهار العلم المكنون.txt",
        pdf_candidates=("إظهار العلم المكنون.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/إظهار العلم.pdf"),
        title_ar="إظهار العلم المكنون عن جادة السبيل المسنون",
        title_id="Izhar al-'Ilm al-Maknun",
        title_en="Revealing Hidden Knowledge of the Sunnah Path",
        sort_order=7,
    ),
    BookSpec(
        book_id="al_masfufah_al_umm",
        series_id="ushul_tahawwulat",
        docx_rel="belum/المصفوفة الأم.docx",
        txt_rel="Sudah_MD_v6/المصفوفة الأم.txt",
        pdf_candidates=("المصفوفة الأم.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/المصفوفة الأم.pdf"),
        title_ar="المصفوفة الأم (منظومة منهج الدمج الرباعي بين الثوابت والمتغيرات)",
        title_id="Al-Masfufah al-Umm",
        title_en="The Mother Matrix of Fourfold Integration",
        sort_order=8,
    ),
    BookSpec(
        book_id="baina_yadai_ad_dajjal",
        series_id="ushul_tahawwulat",
        docx_rel="belum/بين يدي الدجال.docx",
        txt_rel="Sudah_MD_v6/بين يدي الدجال.txt",
        pdf_candidates=("بين_يدي_الدجال.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/بين يدي الدجال.pdf"),
        title_ar="بين يدي الدجال: قراءة تطبيقية لنصوص الفتن ومضلاتها",
        title_id="Baina Yadai ad-Dajjal",
        title_en="Facing the Trials Before the Dajjal",
        sort_order=9,
    ),
    BookSpec(
        book_id="al_ihathah_wal_ihtiyath",
        series_id="ushul_tahawwulat",
        docx_rel="belum/الاحاطة والاحتياط.docx",
        txt_rel="Sudah_MD_v6/الاحاطة والاحتياط.txt",
        pdf_candidates=(
            "الإحاطة والاحتياط من شبه الوقوع فيما أخبر به صلى الله عليه وسلم عند قرب الساعة من العلامات والأشراط.pdf",
            "كتب الحبيب أبي بكر العدني بن علي المشهور/الإحاطة والاحتياط.pdf",
        ),
        title_ar="الإحاطة والاحتياط من شبه الوقوع في علامات الساعة والأشراط",
        title_id="Al-Ihathah wa al-Ihtiyath",
        title_en="Precaution in Reading Eschatological Signs",
        sort_order=10,
    ),
    BookSpec(
        book_id="al_utruhah",
        series_id="ushul_tahawwulat",
        docx_rel="belum/الاطروحة.docx",
        txt_rel="Sudah_MD_v6/الاطروحة.txt",
        pdf_candidates=("كتب الحبيب أبي بكر العدني بن علي المشهور/الأطروحة.pdf",),
        title_ar="الأطروحة في فقه التحولات وسنة المواقف",
        title_id="Al-Utruhah fi Fiqh at-Tahawwulat",
        title_en="Thesis on Fiqh al-Tahawwulat",
        sort_order=11,
    ),
    # Seri Syarah & Manzumah
    BookSpec(
        book_id="at_talid_wat_tharif",
        series_id="syarah_manzumah",
        docx_rel="Sudah/التليد والطارف.docx",
        txt_rel="Sudah_MD_v6/التليد والطارف.txt",
        pdf_candidates=("كتب الحبيب أبي بكر العدني بن علي المشهور/التليد والطارف ٢٠٢٢.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/التليد والطارف.pdf"),
        title_ar="التليد والطارف شرح منظومة فقه التليد وسياقات الطارف",
        title_id="At-Talid wa at-Tharif",
        title_en="Commentary on al-Talid and Modern Contexts",
        sort_order=12,
    ),
    BookSpec(
        book_id="fash_al_aqiq",
        series_id="syarah_manzumah",
        docx_rel="belum/فص العقيق.docx",
        txt_rel="Sudah_MD_v6/فص العقيق.txt",
        pdf_candidates=("فص العقيق  ١٤٤٢.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/فص العقيق.pdf"),
        title_ar="فص العقيق في توثيق مراحل فقه الطريق في مدرسة حضرموت",
        title_id="Fash al-'Aqiq (Sekolah Hadramaut)",
        title_en="Fash al-Aqiq: Stages of the Hadramaut School",
        sort_order=13,
    ),
    BookSpec(
        book_id="az_zaubaah_al_asifah",
        series_id="syarah_manzumah",
        docx_rel="belum/الزوبعة العاصفة.docx",
        txt_rel="Sudah_MD_v6/الزوبعة العاصفة.txt",
        pdf_candidates=("الزوبعة_العاصفة_شرح_المنظومة_الكاشفة.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/الزوبعة العاصفة.pdf"),
        title_ar="الزوبعة العاصفة شرح المنظومة الكاشفة",
        title_id="Az-Zauba'ah al-'Ashifah",
        title_en="Commentary on al-Manzumah al-Kasyifah",
        sort_order=14,
    ),
    BookSpec(
        book_id="al_mahya_al_wadhih",
        series_id="syarah_manzumah",
        docx_rel="belum/المهيع الواضح الميمون.docx",
        txt_rel="Sudah_MD_v6/المهيع الواضح الميمون.txt",
        pdf_candidates=("المهجع_الواضح_الميمون_في_شرح_منظومة_الفكر_الأبوي2015 .pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/المهيع الواضح.pdf"),
        title_ar="المهيع الواضح الميمون في شرح منظومة الفكر الأبوي",
        title_id="Al-Mahya' al-Wadhih al-Maimun",
        title_en="Commentary on the Prophetic Paternal Poem",
        sort_order=15,
    ),
    BookSpec(
        book_id="al_wishaj_al_masruj",
        series_id="syarah_manzumah",
        docx_rel="belum/الوشاج المسروج.docx",
        txt_rel="Sudah_MD_v6/الوشاج المسروج.txt",
        pdf_candidates=("الوشاج_المسروج_شرح_المثلث_المدموج.pdf",),
        title_ar="الوشاج المسروج شرح المثلث المدموج",
        title_id="Al-Wisyaj al-Masruj",
        title_en="Explanation of the Integrated Triad",
        sort_order=16,
    ),
    BookSpec(
        book_id="al_rumuz_wal_ashabi",
        series_id="syarah_manzumah",
        docx_rel="belum/الرموز والأصابع.docx",
        txt_rel="Sudah_MD_v6/الرموز والأصابع.txt",
        pdf_candidates=("كتب الحبيب أبي بكر العدني بن علي المشهور/الرموز والأصابع.pdf",),
        title_ar="الرموز والأصابع في علامات الصانع والماصع",
        title_id="Ar-Rumuz wa al-Ashabi'",
        title_en="Symbols and Signs in Civilization Critique",
        sort_order=17,
    ),
    BookSpec(
        book_id="al_idhah_wal_isyarah",
        series_id="syarah_manzumah",
        docx_rel="belum/الإيضاح والإشارة.docx",
        txt_rel="Sudah_MD_v6/الإيضاح والإشارة.txt",
        pdf_candidates=("الإيضاح_والإشارة.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/الإيضاح والإشارة.pdf"),
        title_ar="الإيضاح والإشارة لشواهد البشارة",
        title_id="Al-Idhah wa al-Isyarah",
        title_en="Clarifications on Prophetic Glad Tidings",
        sort_order=18,
    ),
    BookSpec(
        book_id="at_tanshis_al_matsbut",
        series_id="syarah_manzumah",
        docx_rel="belum/التنصيص المثبوت.docx",
        txt_rel="Sudah_MD_v6/التنصيص المثبوت.txt",
        pdf_candidates=("كتب الحبيب أبي بكر العدني بن علي المشهور/التنصيص المثبوت.pdf",),
        title_ar="التنصيص المثبوت لبيان جادة مدرسة حضرموت",
        title_id="At-Tanshish al-Matsbut",
        title_en="Documenting the Hadramaut Scholarly Path",
        sort_order=19,
    ),
    # Seri Dakwah, Tarbiyah & Suluk
    BookSpec(
        book_id="ihya_lughah_al_islam",
        series_id="dakwah_tarbiyah",
        docx_rel="Sudah/احياء لغة الإسلام العالمية.docx",
        txt_rel="Sudah_MD_v6/احياء لغة الإسلام العالمية.txt",
        pdf_candidates=("إحياء لغة الإسـلام العالمية .pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/إحياء لغة الإسلام.pdf"),
        title_ar="إحياء لغة الإسلام العالمية",
        title_id="Ihya' Lughah al-Islam al-'Alamiyyah",
        title_en="Reviving the Universal Language of Islam",
        sort_order=20,
    ),
    BookSpec(
        book_id="at_tabshirah_ad_dawiyyah",
        series_id="dakwah_tarbiyah",
        docx_rel="Sudah/التبصرة الدعوية.docx",
        txt_rel="Sudah_MD_v6/التبصرة الدعوية.txt",
        pdf_candidates=("التبصرة الدعوية 2015 \u202a\u202c.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/التبصرة الدعوية.pdf"),
        title_ar="التبصرة الدعوية في قراءة فقه المرحلة",
        title_id="At-Tabshirah ad-Da'wiyyah",
        title_en="Insightful Da'wah in the Contemporary Phase",
        sort_order=21,
    ),
    BookSpec(
        book_id="ihya_manhajiyah_an_namath",
        series_id="dakwah_tarbiyah",
        docx_rel="Sudah/إحياء منهجية النمط الأوسط.docx",
        txt_rel="Sudah_MD_v6/إحياء منهجية النمط الأوسط.txt",
        pdf_candidates=("إحياء المنهجية النمط والأوسط 2009  .pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/إحياء منهجية.pdf"),
        title_ar="إحياء منهجية النمط الأوسط في الفهم والتبليغ والتربية",
        title_id="Ihya' Manhajiyah an-Namath al-Awsath",
        title_en="Reviving the Balanced Middle Path",
        sort_order=22,
    ),
    BookSpec(
        book_id="al_hujaj_al_bayyinat",
        series_id="dakwah_tarbiyah",
        docx_rel="belum/الحجج البينات.docx",
        txt_rel="Sudah_MD_v6/الحجج البينات.txt",
        pdf_candidates=("كتب الحبيب أبي بكر العدني بن علي المشهور/الحجج البينات.pdf",),
        title_ar="الحجج البينات في إيضاح العلاقة الشرعية بين الدعوة والدلالة",
        title_id="Al-Hujaj al-Bayyinat",
        title_en="Clear Proofs on Da'wah and Guidance",
        sort_order=23,
    ),
    BookSpec(
        book_id="al_istiqdad_al_hatsitsah",
        series_id="dakwah_tarbiyah",
        docx_rel="belum/الاستعداد الحثيثة.docx",
        txt_rel="Sudah_MD_v6/الاستعداد الحثيثة.txt",
        pdf_candidates=("الاستعداد_الحثيثة_لحماية_الأربطة_من_مزاحمة_المدرسة_الحديثة.pdf",),
        title_ar="الاستعداد الحثيثة لحماية الأربطة من مزاحمة المدرسة الحديثة",
        title_id="Al-Isti'dad al-Hatsitsah",
        title_en="Safeguarding Traditional Ribats",
        sort_order=24,
    ),
    BookSpec(
        book_id="al_abniyah_al_fikriyah",
        series_id="dakwah_tarbiyah",
        docx_rel="belum/الأبنية الفكرية.docx",
        txt_rel="Sudah_MD_v6/الأبنية الفكرية.txt",
        pdf_candidates=("الأبنية الفكرية ، الجامعة لثوابت الطريقة العلوية الحسينية.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/الأبنية الفكرية.pdf"),
        title_ar="الأبنية الفكرية الجامعة لثوابت الطريقة العلوية الحسينية",
        title_id="Al-Abniyah al-Fikriyah",
        title_en="Intellectual Structures of the 'Alawi Tradition",
        sort_order=25,
    ),
    BookSpec(
        book_id="al_marji_at_tarbawi",
        series_id="dakwah_tarbiyah",
        docx_rel="belum/المرجع التربوي.docx",
        txt_rel="Sudah_MD_v6/المرجع التربوي.txt",
        pdf_candidates=("كتب الحبيب أبي بكر العدني بن علي المشهور/المرجع التربوي.pdf",),
        title_ar="المرجع التربوي لمناهج التعليم في الأربطة الشرعية",
        title_id="Al-Marji' at-Tarbawi",
        title_en="Educational Reference for Ribat Curricula",
        sort_order=26,
    ),
    BookSpec(
        book_id="al_munasharah_wal_muazarah",
        series_id="dakwah_tarbiyah",
        docx_rel="belum/المناصرة والمؤازرة.docx",
        txt_rel="Sudah_MD_v6/المناصرة والمؤازرة.txt",
        pdf_candidates=("المناصرة_والمؤزرة.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/المناصرة.pdf"),
        title_ar="المناصرة والمؤازرة بين أرباب الدعوة والفكر",
        title_id="Al-Munasharah wa al-Mu'azarah",
        title_en="Mutual Support Among Scholars and Callers",
        sort_order=27,
    ),
    BookSpec(
        book_id="inqadz_ma_yumkin",
        series_id="dakwah_tarbiyah",
        docx_rel="belum/إنقاذ ما يمكن إنقاذه.docx",
        txt_rel="Sudah_MD_v6/إنقاذ ما يمكن إنقاذه.txt",
        pdf_candidates=("إنقاذ ما يمكن إنقاذه.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/إنقاذ ما يمكن.pdf"),
        title_ar="إنقاذ ما يمكن إنقاذه",
        title_id="Inqadz ma Yumkin Inqadzuhu",
        title_en="Rescuing What Can Be Saved",
        sort_order=28,
    ),
    BookSpec(
        book_id="dalil_al_murid_as_salik",
        series_id="dakwah_tarbiyah",
        docx_rel="belum/دليل المريد السالك.docx",
        txt_rel="Sudah_MD_v6/دليل المريد السالك.txt",
        pdf_candidates=("دليل المريد السالك.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/دليل المريد.pdf"),
        title_ar="دليل المريد السالك إلى منهاج المهتدي والناسك",
        title_id="Dalil al-Murid as-Salik",
        title_en="Guide of the Spiritual Wayfarer",
        sort_order=29,
    ),
    BookSpec(
        book_id="risalah_syakhshiyah",
        series_id="dakwah_tarbiyah",
        docx_rel="belum/رسالة شخصية.docx",
        txt_rel="Sudah_MD_v6/رسالة شخصية.txt",
        pdf_candidates=("رسالة شخصية.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/رسالة شخصية.pdf"),
        title_ar="رسالة شخصية إلى طالب العلم والداعية",
        title_id="Risalah Syakhshiyah",
        title_en="A Personal Epistle to the Seeker",
        sort_order=30,
    ),
    BookSpec(
        book_id="salamah_ad_darain",
        series_id="dakwah_tarbiyah",
        docx_rel="belum/سلامة الدارين.docx",
        txt_rel="Sudah_MD_v6/سلامة الدارين.txt",
        pdf_candidates=("سلامة الدارين.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/سلامة الدارين.pdf"),
        title_ar="سلامة الدارين في التحقق بمقتضيات العلم والعمل",
        title_id="Salamah ad-Darain",
        title_en="Well-Being in Both Abodes",
        sort_order=31,
    ),
    BookSpec(
        book_id="syurut_al_ittishaf",
        series_id="dakwah_tarbiyah",
        docx_rel="belum/شروط الاتصاف.docx",
        txt_rel="Sudah_MD_v6/شروط الاتصاف.txt",
        pdf_candidates=("شروط_الاتصاف_لمن_يريد_مطالعة_كتب_الأسلاف.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/شروط الاتصاف.pdf"),
        title_ar="شروط الاتصاف لمن يريد مطالعة كتب الأسلاف",
        title_id="Syurut al-Ittishaf",
        title_en="Prerequisites for Reading Classical Works",
        sort_order=32,
    ),
    BookSpec(
        book_id="mabadi_as_suluk",
        series_id="dakwah_tarbiyah",
        docx_rel="belum/مبادئ السلوك.docx",
        txt_rel="Sudah_MD_v6/مبادئ السلوك.txt",
        pdf_candidates=("مبادئ السلوك.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/مبادئ السلوك.pdf"),
        title_ar="مبادئ السلوك في علم التربية الروحية",
        title_id="Mabadi' as-Suluk",
        title_en="Foundations of Spiritual Conduct",
        sort_order=33,
    ),
    BookSpec(
        book_id="manhaj_as_salamah",
        series_id="dakwah_tarbiyah",
        docx_rel="belum/منهج السلامة الواعي.docx",
        txt_rel="Sudah_MD_v6/منهج السلامة الواعي.txt",
        pdf_candidates=("منهج السلامة 2010 .pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/منهج السلامة.pdf"),
        title_ar="منهج السلامة الواعي",
        title_id="Manhaj as-Salamah al-Wa'i",
        title_en="The Conscious Path of Safety",
        sort_order=34,
    ),
    BookSpec(
        book_id="nafkh_ar_ruh",
        series_id="dakwah_tarbiyah",
        docx_rel="belum/نفخ الروح.docx",
        txt_rel="Sudah_MD_v6/نفخ الروح.txt",
        pdf_candidates=("نفخ_الروح_في_جسد_التصوف_المذبوح.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/نفخ الروح.pdf"),
        title_ar="نفخ الروح في جسد التصوف المذبوح",
        title_id="Nafkh ar-Ruh",
        title_en="Breathing Life into Authentic Tasawwuf",
        sort_order=35,
    ),
    # Seri Marsad Nabawi, Sirah & Pemikiran
    BookSpec(
        book_id="at_takwin_al_adami",
        series_id="tarikh_marsad",
        docx_rel="Sudah/التكوين الآدمي.docx",
        txt_rel="Sudah_MD_v6/التكوين الآدمي.txt",
        pdf_candidates=("التكوين_الآدمي.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/التكوين الآدمي.pdf"),
        title_ar="التكوين الآدمي بين سياق الديانة وسياق التاريخ",
        title_id="At-Takwin al-Adami",
        title_en="Human Formation in Scripture and History",
        sort_order=36,
    ),
    BookSpec(
        book_id="al_marsad_an_nabawi_1",
        series_id="tarikh_marsad",
        docx_rel="Sudah/المرصد النبوي ج١.docx",
        txt_rel="Sudah_MD_v6/المرصد النبوي ج١.txt",
        pdf_candidates=("المرصد النبوي.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/المرصد النبوي ١.pdf"),
        title_ar="المرصد النبوي: تقارير واستقراءات (الجزء الأول)",
        title_id="Al-Marsad an-Nabawi Jilid 1",
        title_en="Al-Marsad al-Nabawi Vol. 1",
        sort_order=37,
    ),
    BookSpec(
        book_id="al_marsad_an_nabawi_2",
        series_id="tarikh_marsad",
        docx_rel="Sudah/المرصد النبوي ج٢.docx",
        txt_rel="Sudah_MD_v6/المرصد النبوي ج٢.txt",
        pdf_candidates=("مقالات المرصد النبوي ج٢.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/المرصد النبوي ٢.pdf"),
        title_ar="مقالات المرصد النبوي (الجزء الثاني)",
        title_id="Al-Marsad an-Nabawi Jilid 2",
        title_en="Al-Marsad al-Nabawi Vol. 2",
        sort_order=38,
    ),
    BookSpec(
        book_id="al_marsad_an_nabawi_3",
        series_id="tarikh_marsad",
        docx_rel="belum/المرصد النبوي ج٣.docx",
        txt_rel="Sudah_MD_v6/المرصد النبوي ج٣.txt",
        pdf_candidates=("مقالات المرصد النبوي ج٣.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/المرصد النبوي ٣.pdf"),
        title_ar="مقالات المرصد النبوي (الجزء الثالث)",
        title_id="Al-Marsad an-Nabawi Jilid 3",
        title_en="Al-Marsad al-Nabawi Vol. 3",
        sort_order=39,
    ),
    BookSpec(
        book_id="al_marsad_an_nabawi_4",
        series_id="tarikh_marsad",
        docx_rel="belum/المرصد النبوي ج٤.docx",
        txt_rel="Sudah_MD_v6/المرصد النبوي ج٤.txt",
        pdf_candidates=("مقالات المرصد النبوي ج٤.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/المرصد النبوي ٤.pdf"),
        title_ar="مقالات المرصد النبوي (الجزء الرابع)",
        title_id="Al-Marsad an-Nabawi Jilid 4",
        title_en="Al-Marsad al-Nabawi Vol. 4",
        sort_order=40,
    ),
    BookSpec(
        book_id="ash_shiddiq_al_akbar",
        series_id="tarikh_marsad",
        docx_rel="belum/الصديق الأكبر.docx",
        txt_rel="Sudah_MD_v6/الصديق الأكبر.txt",
        pdf_candidates=("الصديق الأكبر والإمام الأبر1435.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/الصديق الأكبر.pdf"),
        title_ar="الصديق الأكبر والإمام الأبر: سيرة ومواقف",
        title_id="Ash-Shiddiq al-Akbar wa al-Imam al-Abar",
        title_en="Abu Bakr al-Siddiq in Prophetic History",
        sort_order=41,
    ),
    BookSpec(
        book_id="al_mustasyriqun_wat_tanwiriyyun",
        series_id="tarikh_marsad",
        docx_rel="belum/المستشرقون والتنويريون.docx",
        txt_rel="Sudah_MD_v6/المستشرقون والتنويريون.txt",
        pdf_candidates=("المستشرقون والتنويريون.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/المستشرقون.pdf"),
        title_ar="المستشرقون والتنويريون وقضايا الغزو الفكري",
        title_id="Al-Mustasyriqun wa at-Tanwiriyyun",
        title_en="Orientalists and Enlightenment Currents",
        sort_order=42,
    ),
    BookSpec(
        book_id="al_muwajahah_as_safirah",
        series_id="tarikh_marsad",
        docx_rel="belum/المواجهة السافرة.docx",
        txt_rel="Sudah_MD_v6/المواجهة السافرة.txt",
        pdf_candidates=("المواجهة السافرة نسخة جيدة.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/المواجهة السافرة.pdf"),
        title_ar="المواجهة السافرة بين البصيرة النبوية والمخططات الدخيلة",
        title_id="Al-Muwajahah as-Safirah",
        title_en="Clear Confrontation Through Prophetic Insight",
        sort_order=43,
    ),
    BookSpec(
        book_id="taqlib_al_ardh_al_khasyiah",
        series_id="tarikh_marsad",
        docx_rel="belum/تقليب الأرض الخاشعة.docx",
        txt_rel="Sudah_MD_v6/تقليب الأرض الخاشعة.txt",
        pdf_candidates=("تقليب الأرض الخاشعة.pdf", "كتب الحبيب أبي بكر العدني بن علي المشهور/تقليب الأرض.pdf"),
        title_ar="تقليب الأرض الخاشعة في الذب عن منهج الفئة الطائعة",
        title_id="Taqlib al-Ardh al-Khasyi'ah",
        title_en="Defending the Methodology of the Faithful",
        sort_order=44,
    ),
]


def _resolve_existing(base: Path, rel_options: tuple[str, ...] | str) -> Path:
    opts = (rel_options,) if isinstance(rel_options, str) else rel_options
    for rel in opts:
        cand = (base / rel).resolve()
        if cand.exists():
            return cand
        # NFC/NFD fallback untuk macOS HFS+/APFS
        for form in ("NFC", "NFD"):
            cand_norm = (base / unicodedata.normalize(form, rel)).resolve()
            if cand_norm.exists():
                return cand_norm
    raise FileNotFoundError(f"Berkas tidak ditemukan di {base}: {opts}")


def _resolve_best_pdf(candidates: tuple[str, ...]) -> Path:
    existing = []
    for rel in candidates:
        cand_path = Path(rel)
        if cand_path.is_absolute():
            for form in ("NFC", "NFD"):
                p_norm = Path(unicodedata.normalize(form, str(cand_path)))
                if p_norm.exists():
                    existing.append(p_norm)
                    break
            continue
        try:
            existing.append(_resolve_existing(PDF_ROOT, rel))
        except FileNotFoundError:
            pass
    if not existing:
        raise FileNotFoundError(f"PDF tidak ditemukan untuk: {candidates}")
    # Pilih yang punya outline lebih banyak, lalu halaman lebih banyak, lalu ukuran file
    best = existing[0]
    best_score = (-1, -1, -1)
    for p in existing:
        d = pymupdf.open(str(p))
        score = (len(d.get_toc(simple=True)), len(d), p.stat().st_size)
        d.close()
        if score > best_score:
            best = p
            best_score = score
    return best


def build_cover_assets(
    *,
    doc: pymupdf.Document,
    book_id: str,
    version: int,
    out_dir: Path,
    flutter_cover_dir: Path | None,
) -> tuple[Path, str]:
    out_dir.mkdir(parents=True, exist_ok=True)
    pix = doc[0].get_pixmap(dpi=220)
    img = Image.frombytes("RGB", [pix.width, pix.height], pix.samples)

    # Server/high-res thumbnail (720x1080)
    full_cover = out_dir / f"{book_id}_v{version}_cover.webp"
    hi = img.copy()
    hi.thumbnail((720, 1080), Image.Resampling.LANCZOS)
    hi.save(str(full_cover), format="WEBP", quality=85, method=6)

    # Compact-sharp offline asset cover untuk UI Flutter (560x800 Retina)
    if flutter_cover_dir is not None:
        flutter_cover_dir.mkdir(parents=True, exist_ok=True)
        lo = img.copy()
        lo.thumbnail((560, 800), Image.Resampling.LANCZOS)
        lo.save(str(flutter_cover_dir / f"{book_id}.webp"), format="WEBP", quality=88, method=6)

    return full_cover, full_cover.name


def main() -> None:
    parser = argparse.ArgumentParser(description="Kemas & Sinkronkan 44 Kitab Fikih Tahawwulat (.otbook v2)")
    parser.add_argument("--audit-only", action="store_true", help="Hanya audit offset & TOC ke-44 kitab tanpa mengemas biner.")
    parser.add_argument("--book-id", default="", help="Proses satu book_id tertentu saja.")
    parser.add_argument("--register-db", action="store_true", help="Daftarkan ke-44 kitab + bundel ke data/maktabah.db & fts_vault.db.")
    parser.add_argument("--force", action="store_true", help="Kemas ulang meskipun kontainer v2 sudah ada di cache.")
    parser.add_argument("--overwrite-covers", action="store_true", help="Timpa aset sampul .webp yang sudah terkurasi di assets/covers/.")
    parser.add_argument("--sync-flutter", action="store_true", help="Salin 43 .otbook gratis, 44 TOC, BundledFreeBookKeys, dan free_search_v3.otidx ke proyek Flutter.")
    args = parser.parse_args()

    cfg = load_settings()
    fts_vault = ServerFtsVault(cfg.data_dir / "fts_vault.db")
    db = Database(cfg.db_path)
    flutter_cover_dir = REPO_ROOT / "ngaji_tahawwulat/assets/covers"
    catalog_meta_out = REPO_ROOT / "ngaji_tahawwulat/assets/data/books_catalog.json"

    specs = [s for s in CATALOG_SPECS if not args.book_id or s.book_id == args.book_id]
    print(f"Memproses {len(specs)} kitab Fikih Tahawwulat (audit_only={args.audit_only})...")

    exported_catalog: list[dict[str, Any]] = []
    seen_books: set[str] = set()

    for spec in specs:
        assert spec.book_id not in seen_books, f"Duplikat book_id: {spec.book_id}"
        seen_books.add(spec.book_id)

        docx_path = _resolve_existing(WORD_ROOT, spec.docx_rel)
        txt_path = None
        if spec.txt_rel:
            try:
                txt_path = _resolve_existing(WORD_ROOT, spec.txt_rel)
            except FileNotFoundError:
                txt_path = None
        pdf_path = _resolve_best_pdf(spec.pdf_candidates)

        series_id_title, series_ar_title = SERIES_TITLES[spec.series_id]
        out_dir = cfg.books_storage_dir / spec.book_id
        out_dir.mkdir(parents=True, exist_ok=True)
        book_version = 2
        manifest_file = out_dir / f"{spec.book_id}_v{book_version}_manifest.secret.json"
        otb_file = out_dir / f"{spec.book_id}_v{book_version}.otbook"
        sample_file = out_dir / f"{spec.book_id}_v{book_version}_sample.pdf"
        cover_file = out_dir / f"{spec.book_id}_v{book_version}_cover.webp"
        toc_file = out_dir / f"{spec.book_id}_v{book_version}_toc.json"
        flutter_cover = flutter_cover_dir / f"{spec.book_id}.webp"

        if (
            not args.audit_only
            and not args.force
            and manifest_file.exists()
            and otb_file.exists()
            and sample_file.exists()
            and cover_file.exists()
            and toc_file.exists()
            and flutter_cover.exists()
        ):
            cached_m = json.loads(manifest_file.read_text(encoding="utf-8"))
            from app.otbook_crypto import b64u_decode
            cek = b64u_decode(cached_m["cek_b64"])
            page_count = int(cached_m["page_count"])
            printed_offset = int(cached_m["printed_page_offset"])
            actual_sample = int(cached_m["sample_pages"])
            toc_entries = json.loads(toc_file.read_text(encoding="utf-8"))
            otb_size = int(cached_m["otbook_size"])
            otb_sha = str(cached_m["otbook_sha256"])
            print(
                f"  [{spec.sort_order:02d}] {spec.book_id:30} | cached v2 reuse (pdf={page_count}, toc={len(toc_entries)})",
                flush=True,
            )
            meta_entry = {
                "book_id": spec.book_id,
                "book_version": book_version,
                "series_id": spec.series_id,
                "series_title_id": series_id_title,
                "series_title_ar": series_ar_title,
                "title_ar": spec.title_ar,
                "title_id": spec.title_id,
                "title_en": spec.title_en,
                "short_title_ar": SHORT_TITLES_MAP.get(spec.book_id, (spec.title_ar, spec.title_id))[0],
                "short_title_id": SHORT_TITLES_MAP.get(spec.book_id, (spec.title_ar, spec.title_id))[1],
                "author_ar": AUTHOR_AR_DEFAULT,
                "author_id": AUTHOR_ID_DEFAULT,
                "editor_ar": "رفلي حسين" if spec.book_id == "syarh_al_usus" else "",
                "publisher_ar": "مكتبة التراث المفتوح",
                "language": "ar",
                "synopsis_ar": spec.synopsis_ar or f"{spec.title_ar} — من مؤلفات الحبيب أبي بكر العدني بن علي المشهور في علم فقه التحولات.",
                "synopsis_id": spec.synopsis_id or f"Karya al-Habib Abu Bakr al-'Adni ibn 'Ali al-Masyhur dalam disiplin Fikih Tahawwulat ({page_count} halaman).",
                "page_count": page_count,
                "printed_page_offset": printed_offset,
                "sample_pages": actual_sample,
                "dimensions_cm": "17 × 24 cm" if spec.book_id == "syarh_al_usus" else "15 × 21 cm",
                "lessons_count": 39 if spec.book_id == "syarh_al_usus" else 0,
                "footnotes_count": 778 if spec.book_id == "syarh_al_usus" else 0,
                "toc_count": len(toc_entries),
                "has_reflow": False,
                "is_free": spec.is_free,
                "is_owned": spec.is_free,
                "price_idr": spec.price_idr,
                "regular_price_idr": spec.regular_price_idr,
                "price_usd": spec.price_usd,
                "otbook_size": otb_size,
                "otbook_sha256": otb_sha,
                "sample_url": f"https://maktabah.openturath.id/api/v1/maktabah/files/public?key={spec.book_id}/{sample_file.name}",
                "cover_url": f"https://maktabah.openturath.id/api/v1/maktabah/files/public?key={spec.book_id}/{cover_file.name}",
                "sort_order": spec.sort_order,
            }
            exported_catalog.append(meta_entry)
            if args.register_db:
                now = utc_now_iso()
                wrapped_cek = encrypt_kek_secret(cfg.kek, cek, spec.book_id, book_version)
                with db.connect() as conn:
                    conn.execute(
                        """
                        INSERT INTO books (
                            book_id, book_version, series_id, series_title_id, series_title_ar,
                            title_ar, title_id, title_en, author_ar, author_id, editor_ar, publisher_ar,
                            language, synopsis_ar, synopsis_id, page_count, printed_page_offset, sample_pages,
                            dimensions_cm, lessons_count, footnotes_count, toc_count, has_reflow,
                            is_free, is_published, price_idr, regular_price_idr, price_usd,
                            otbook_object_key, otbook_size, otbook_sha256, sample_object_key, cover_object_key,
                            wrapped_cek_b64, sort_order, created_at, updated_at
                        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, 1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                        ON CONFLICT(book_id) DO UPDATE SET
                            book_version = excluded.book_version,
                            series_id = excluded.series_id,
                            series_title_id = excluded.series_title_id,
                            series_title_ar = excluded.series_title_ar,
                            title_ar = excluded.title_ar,
                            title_id = excluded.title_id,
                            title_en = excluded.title_en,
                            synopsis_ar = excluded.synopsis_ar,
                            synopsis_id = excluded.synopsis_id,
                            page_count = excluded.page_count,
                            printed_page_offset = excluded.printed_page_offset,
                            sample_pages = excluded.sample_pages,
                            toc_count = excluded.toc_count,
                            has_reflow = 0,
                            is_free = excluded.is_free,
                            price_idr = excluded.price_idr,
                            regular_price_idr = excluded.regular_price_idr,
                            otbook_object_key = excluded.otbook_object_key,
                            otbook_size = excluded.otbook_size,
                            otbook_sha256 = excluded.otbook_sha256,
                            sample_object_key = excluded.sample_object_key,
                            cover_object_key = excluded.cover_object_key,
                            wrapped_cek_b64 = excluded.wrapped_cek_b64,
                            sort_order = excluded.sort_order,
                            updated_at = excluded.updated_at
                        """,
                        (
                            spec.book_id, book_version, spec.series_id, series_id_title, series_ar_title,
                            spec.title_ar, spec.title_id, spec.title_en, AUTHOR_AR_DEFAULT, AUTHOR_ID_DEFAULT,
                            meta_entry["editor_ar"], meta_entry["publisher_ar"], "ar",
                            meta_entry["synopsis_ar"], meta_entry["synopsis_id"], page_count, printed_offset,
                            actual_sample, meta_entry["dimensions_cm"], meta_entry["lessons_count"],
                            meta_entry["footnotes_count"], len(toc_entries), 1 if spec.is_free else 0,
                            spec.price_idr, spec.regular_price_idr, spec.price_usd,
                            f"{spec.book_id}/{otb_file.name}", otb_size, otb_sha,
                            f"{spec.book_id}/{sample_file.name}", f"{spec.book_id}/{cover_file.name}",
                            wrapped_cek, spec.sort_order, now, now,
                        ),
                    )
            continue

        doc = pymupdf.open(str(pdf_path))
        modified_pdf_bytes: bytes | None = None
        try:
            # Khusus syarh_al_usus: pastikan halaman 1 PDF memuat gambar sampul depan berwarna
            if spec.book_id == "syarh_al_usus" and len(doc) >= 1:
                front_cov = Path("/Users/apple/Downloads/Syarh_al-Usus_Darul_Minhaj_Final/غلاف_أمامي_شرح_الأسس_والمنطلقات_300DPI.png")
                p0_pix = doc[0].get_pixmap(dpi=72)
                p0_rgb = Image.frombytes("RGB", [p0_pix.width, p0_pix.height], p0_pix.samples)
                lo, hi = min(c[0] for c in p0_rgb.getextrema()), max(c[1] for c in p0_rgb.getextrema())
                if front_cov.exists() and lo >= 250 and hi == 255:
                    rect0 = doc[0].rect
                    doc.delete_page(0)
                    pg0 = doc.new_page(pno=0, width=rect0.width, height=rect0.height)
                    pg0.insert_image(pg0.rect, filename=str(front_cov), keep_proportion=False)
                    modified_pdf_bytes = doc.tobytes(deflate=True, garbage=3)
            page_count = len(doc)
            # Khusus syarh_al_usus offset tercetak adalah 1 dan outline PDF sudah terkurasi (1110)
            if spec.book_id == "syarh_al_usus":
                printed_offset = 1
                docx_paras = read_docx_paragraphs(docx_path)
                word_pages, w_max = parse_word_pages(docx_path, txt_path, book_title_ar=spec.title_ar)
                toc_entries, toc_src = extract_verified_toc(
                    doc=doc,
                    pdf_path=pdf_path,
                    docx_paras=docx_paras,
                    word_pages=word_pages,
                    txt_fallback_path=txt_path,
                    printed_offset=printed_offset,
                    book_title_ar=spec.title_ar,
                )
            else:
                docx_paras = read_docx_paragraphs(docx_path)
                word_pages, w_max = parse_word_pages(docx_path, txt_path, book_title_ar=spec.title_ar)
                printed_offset = detect_printed_page_offset(doc, w_max)
                toc_entries, toc_src = extract_verified_toc(
                    doc=doc,
                    pdf_path=pdf_path,
                    docx_paras=docx_paras,
                    word_pages=word_pages,
                    txt_fallback_path=txt_path,
                    printed_offset=printed_offset,
                    book_title_ar=spec.title_ar,
                )

            sample_sample_title = toc_entries[0]["title"][:30] if toc_entries else "-"
            last_toc_pg = toc_entries[-1]["pdf_page"] if toc_entries else 0
            print(
                f"  [{spec.sort_order:02d}] {spec.book_id:30} | pdf={page_count:4} | off={printed_offset:2} "
                f"| toc={len(toc_entries):4} ({toc_src:17}) | p1='{sample_sample_title}' last_pg={last_toc_pg}",
                flush=True,
            )

            if args.audit_only:
                continue

            # 1. Sample 30 hal + Sampul WEBP
            sample_file = out_dir / f"{spec.book_id}_v{book_version}_sample.pdf"
            actual_sample = min(page_count, 30)
            sdoc = pymupdf.open()
            try:
                sdoc.insert_pdf(doc, from_page=0, to_page=actual_sample - 1)
            except Exception:
                sdoc.close()
                try:
                    rebuilt = pymupdf.open("pdf", doc.tobytes(garbage=2, deflate=True))
                    rebuilt.select(list(range(actual_sample)))
                    sdoc = rebuilt
                except Exception:
                    sdoc = pymupdf.open()
                    for pi in range(actual_sample):
                        pix = doc[pi].get_pixmap(dpi=130)
                        pg = sdoc.new_page(width=pix.width, height=pix.height)
                        pg.insert_image(pg.rect, pixmap=pix)
            s_toc = []
            prev_lvl = 0
            for e in toc_entries:
                if e["pdf_page"] <= actual_sample:
                    lvl = 1 if prev_lvl == 0 else max(1, min(prev_lvl + 1, int(e["level"])))
                    s_toc.append([lvl, e["title"], e["pdf_page"]])
                    prev_lvl = lvl
            if s_toc:
                try:
                    sdoc.set_toc(s_toc)
                except Exception:
                    pass
            sdoc.save(str(sample_file), deflate=True, garbage=4)
            sdoc.close()

            # Jangan menimpa sampul kurasi di assets/covers/ kecuali --overwrite-covers
            existing_flutter_cover = flutter_cover_dir / f"{spec.book_id}.webp"
            if not args.overwrite_covers and existing_flutter_cover.exists():
                cover_file = out_dir / f"{spec.book_id}_v{book_version}_cover.webp"
                shutil.copy2(existing_flutter_cover, cover_file)
            else:
                syarh_final_png = Path(
                    "/Users/apple/Downloads/Syarh_al-Usus_Darul_Minhaj_Final/غلاف_أمامي_شرح_الأسس_والمنطلقات_300DPI.png"
                )
                if spec.book_id == "syarh_al_usus" and syarh_final_png.exists():
                    cover_file = out_dir / f"{spec.book_id}_v{book_version}_cover.webp"
                    im_src = Image.open(syarh_final_png).convert("RGB")
                    hi = im_src.copy()
                    hi.thumbnail((720, 1080), Image.Resampling.LANCZOS)
                    hi.save(str(cover_file), format="WEBP", quality=88, method=6)
                    flutter_cover_dir.mkdir(parents=True, exist_ok=True)
                    lo = im_src.copy()
                    lo.thumbnail((560, 800), Image.Resampling.LANCZOS)
                    lo.save(str(existing_flutter_cover), format="WEBP", quality=90, method=6)
                else:
                    cover_file, _ = build_cover_assets(
                        doc=doc,
                        book_id=spec.book_id,
                        version=book_version,
                        out_dir=out_dir,
                        flutter_cover_dir=flutter_cover_dir,
                    )

            # 2. Teks bersih Word/Markdown per halaman -> HANYA ke server FTS vault & HMAC-SSE buta
            if spec.book_id == "syarh_al_usus":
                # Prioritaskan Markdown tahqiq final terbaru (cocok 1:1 dengan PDF Darul Minhaj Final)
                md_final = Path(
                    "/Users/apple/Downloads/Syarh_al-Usus_Darul_Minhaj_Final/شرح_الأسس_والمنطلقات_محقق.md"
                )
                md_canon = WORD_ROOT / "06_FIKIH_TAHAWWULAT/fikih tahawwulat/شرح الأسس والمنطلقات — النسخة النهائية (Markdown).md"
                md_source = md_final if md_final.exists() else (md_canon if md_canon.exists() else None)
                from app.arabic_text import build_search_and_reflow
                search_pages, _ = build_search_and_reflow(
                    doc=doc,
                    toc_entries=toc_entries,
                    printed_page_offset=printed_offset,
                    md_path=md_source,
                    figs_dir=None,
                )
            else:
                search_pages = build_clean_word_search_pages(
                    word_pages=word_pages,
                    toc_entries=toc_entries,
                    total_pdf_pages=page_count,
                    printed_offset=printed_offset,
                )
        finally:
            doc.close()

        # Simpan FTS halaman Word secara privat di server
        fts_vault.replace_book_pages(spec.book_id, search_pages)

        # Kemas .otbook v2 BEBAS teks Word/Reflow mentah!
        cek = secrets.token_bytes(32)
        sse_payload = build_sse_payload(
            cek=cek,
            book_id=spec.book_id,
            book_version=book_version,
            search_pages=search_pages,
            toc_entries=toc_entries,
        )
        kwic_payload = build_kwic_shards_payload(
            cek=cek,
            book_id=spec.book_id,
            book_version=book_version,
            search_pages=search_pages,
        )
        pdf_bytes = modified_pdf_bytes if modified_pdf_bytes is not None else pdf_path.read_bytes()
        pkg = build_otbook_container(
            book_id=spec.book_id,
            book_version=book_version,
            cek=cek,
            pdf_bytes=pdf_bytes,
            page_count=page_count,
            printed_page_offset=printed_offset,
            toc_entries=toc_entries,
            search_pages=None,   # ZERO plaintext Word search stream in client!
            reflow_payload=None, # ZERO plaintext Word reflow stream in client!
            sse_payload=sse_payload,
            kwic_payload=kwic_payload,
            container_version=OTBOOK_V2,
        )

        otb_file = out_dir / f"{spec.book_id}_v{book_version}.otbook"
        otb_file.write_bytes(pkg.otbook_bytes)
        toc_file = out_dir / f"{spec.book_id}_v{book_version}_toc.json"
        toc_file.write_text(json.dumps(toc_entries, ensure_ascii=False, indent=2), encoding="utf-8")

        manifest = {
            "book_id": spec.book_id,
            "book_version": book_version,
            "page_count": page_count,
            "printed_page_offset": printed_offset,
            "sample_pages": actual_sample,
            "toc_count": len(toc_entries),
            "toc_source": toc_src,
            "sse_tokens_count": len(sse_payload["tokens"]),
            "has_reflow": False,
            "otbook_filename": otb_file.name,
            "otbook_size": pkg.file_size,
            "otbook_sha256": pkg.sha256_hex,
            "sample_filename": sample_file.name,
            "cover_filename": cover_file.name,
            "cek_b64": b64u_decode_safe_b64(cek),
        }
        (out_dir / f"{spec.book_id}_v{book_version}_manifest.secret.json").write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2),
            encoding="utf-8",
        )

        meta_entry = {
            "book_id": spec.book_id,
            "book_version": book_version,
            "series_id": spec.series_id,
            "series_title_id": series_id_title,
            "series_title_ar": series_ar_title,
            "title_ar": spec.title_ar,
            "title_id": spec.title_id,
            "title_en": spec.title_en,
            "short_title_ar": SHORT_TITLES_MAP.get(spec.book_id, (spec.title_ar, spec.title_id))[0],
            "short_title_id": SHORT_TITLES_MAP.get(spec.book_id, (spec.title_ar, spec.title_id))[1],
            "author_ar": AUTHOR_AR_DEFAULT,
            "author_id": AUTHOR_ID_DEFAULT,
            "editor_ar": "رفلي حسين" if spec.book_id == "syarh_al_usus" else "",
            "publisher_ar": "مكتبة التراث المفتوح",
            "language": "ar",
            "synopsis_ar": spec.synopsis_ar or f"{spec.title_ar} — من مؤلفات الحبيب أبي بكر العدني بن علي المشهور في علم فقه التحولات.",
            "synopsis_id": spec.synopsis_id or f"Karya al-Habib Abu Bakr al-'Adni ibn 'Ali al-Masyhur dalam disiplin Fikih Tahawwulat ({page_count} halaman).",
            "page_count": page_count,
            "printed_page_offset": printed_offset,
            "sample_pages": actual_sample,
            "dimensions_cm": "17 × 24 cm" if spec.book_id == "syarh_al_usus" else "15 × 21 cm",
            "lessons_count": 39 if spec.book_id == "syarh_al_usus" else 0,
            "footnotes_count": 778 if spec.book_id == "syarh_al_usus" else 0,
            "toc_count": len(toc_entries),
            "has_reflow": False,
            "is_free": spec.is_free,
            "is_owned": spec.is_free,
            "price_idr": spec.price_idr,
            "regular_price_idr": spec.regular_price_idr,
            "price_usd": spec.price_usd,
            "otbook_size": pkg.file_size,
            "otbook_sha256": pkg.sha256_hex,
            "sample_url": f"https://maktabah.openturath.id/api/v1/maktabah/files/public?key={spec.book_id}/{sample_file.name}",
            "cover_url": f"https://maktabah.openturath.id/api/v1/maktabah/files/public?key={spec.book_id}/{cover_file.name}",
            "sort_order": spec.sort_order,
        }
        exported_catalog.append(meta_entry)

        if args.register_db:
            now = utc_now_iso()
            wrapped_cek = encrypt_kek_secret(cfg.kek, cek, spec.book_id, book_version)
            with db.connect() as conn:
                conn.execute(
                    """
                    INSERT INTO books (
                        book_id, book_version, series_id, series_title_id, series_title_ar,
                        title_ar, title_id, title_en, author_ar, author_id, editor_ar, publisher_ar,
                        language, synopsis_ar, synopsis_id, page_count, printed_page_offset, sample_pages,
                        dimensions_cm, lessons_count, footnotes_count, toc_count, has_reflow,
                        is_free, is_published, price_idr, regular_price_idr, price_usd,
                        otbook_object_key, otbook_size, otbook_sha256, sample_object_key, cover_object_key,
                        wrapped_cek_b64, sort_order, created_at, updated_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, 1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(book_id) DO UPDATE SET
                        book_version = excluded.book_version,
                        series_id = excluded.series_id,
                        series_title_id = excluded.series_title_id,
                        series_title_ar = excluded.series_title_ar,
                        title_ar = excluded.title_ar,
                        title_id = excluded.title_id,
                        title_en = excluded.title_en,
                        synopsis_ar = excluded.synopsis_ar,
                        synopsis_id = excluded.synopsis_id,
                        page_count = excluded.page_count,
                        printed_page_offset = excluded.printed_page_offset,
                        sample_pages = excluded.sample_pages,
                        toc_count = excluded.toc_count,
                        has_reflow = 0,
                        is_free = excluded.is_free,
                        price_idr = excluded.price_idr,
                        regular_price_idr = excluded.regular_price_idr,
                        otbook_object_key = excluded.otbook_object_key,
                        otbook_size = excluded.otbook_size,
                        otbook_sha256 = excluded.otbook_sha256,
                        sample_object_key = excluded.sample_object_key,
                        cover_object_key = excluded.cover_object_key,
                        wrapped_cek_b64 = excluded.wrapped_cek_b64,
                        sort_order = excluded.sort_order,
                        updated_at = excluded.updated_at
                    """,
                    (
                        spec.book_id, book_version, spec.series_id, series_id_title, series_ar_title,
                        spec.title_ar, spec.title_id, spec.title_en, AUTHOR_AR_DEFAULT, AUTHOR_ID_DEFAULT,
                        meta_entry["editor_ar"], meta_entry["publisher_ar"], "ar",
                        meta_entry["synopsis_ar"], meta_entry["synopsis_id"], page_count, printed_offset,
                        actual_sample, meta_entry["dimensions_cm"], meta_entry["lessons_count"],
                        meta_entry["footnotes_count"], len(toc_entries), 1 if spec.is_free else 0,
                        spec.price_idr, spec.regular_price_idr, spec.price_usd,
                        f"{spec.book_id}/{otb_file.name}", pkg.file_size, pkg.sha256_hex,
                        f"{spec.book_id}/{sample_file.name}", f"{spec.book_id}/{cover_file.name}",
                        wrapped_cek, spec.sort_order, now, now,
                    ),
                )

    if not args.audit_only and exported_catalog:
        single_book_mode = bool(args.book_id)
        catalog_meta_out.parent.mkdir(parents=True, exist_ok=True)
        if single_book_mode and catalog_meta_out.exists():
            existing_payload = json.loads(catalog_meta_out.read_text(encoding="utf-8"))
            updated_by_id = {b["book_id"]: b for b in exported_catalog}
            merged_books: list[dict[str, Any]] = []
            seen_merged: set[str] = set()
            for prev in existing_payload.get("books", []):
                bid = prev.get("book_id")
                if bid in updated_by_id:
                    merged_books.append(updated_by_id[bid])
                    seen_merged.add(bid)
                else:
                    merged_books.append(prev)
                    if bid:
                        seen_merged.add(bid)
            for bid, entry in updated_by_id.items():
                if bid not in seen_merged:
                    merged_books.append(entry)
            existing_payload["books"] = merged_books
            catalog_meta_out.write_text(
                json.dumps(existing_payload, ensure_ascii=False, indent=2),
                encoding="utf-8",
            )
            print(
                f"Katalog metadata klien diperbarui (merge {len(exported_catalog)} kitab; total {len(merged_books)} kitab) di {catalog_meta_out}."
            )
        else:
            all_ids = [b["book_id"] for b in exported_catalog]
            paid_ids = [b["book_id"] for b in exported_catalog if not b.get("is_free", False)]
            bundle_meta = {
                "bundle_id": "maktabah_tahawwulat_lengkap",
                "title_id": "Bundel Lengkap Maktabah Fikih Tahawwulat (44 Kitab)",
                "title_ar": "المكتبة الكاملة لفقه التحولات (٤٤ كتابًا)",
                "title_en": "Complete Fiqh al-Tahawwulat Library Bundle (44 Books)",
                "description_id": "Akses penuh ke kitab induk berbayar Syarh al-Usus wa al-Munthalaqat beserta koleksi 43 kitab matan, syarah, dan risalah Fikih Tahawwulat.",
                "book_ids": all_ids,
                "remaining_book_ids": paid_ids,
                "price_idr": 99000,
                "base_price_idr": 99000,
                "regular_price_idr": 149000,
                "is_fully_owned": False,
            }
            if args.register_db:
                now = utc_now_iso()
                with db.connect() as conn:
                    conn.execute(
                        """
                        INSERT INTO bundles (
                            bundle_id, title_id, title_ar, title_en, description_id,
                            book_ids_json, price_idr, regular_price_idr, is_active, sort_order, created_at
                        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1, 1, ?)
                        ON CONFLICT(bundle_id) DO UPDATE SET
                            title_id = excluded.title_id,
                            title_ar = excluded.title_ar,
                            title_en = excluded.title_en,
                            description_id = excluded.description_id,
                            book_ids_json = excluded.book_ids_json,
                            price_idr = excluded.price_idr,
                            regular_price_idr = excluded.regular_price_idr,
                            is_active = 1
                        """,
                        (
                            bundle_meta["bundle_id"],
                            bundle_meta["title_id"],
                            bundle_meta["title_ar"],
                            bundle_meta["title_en"],
                            bundle_meta["description_id"],
                            json.dumps(all_ids),
                            bundle_meta["price_idr"],
                            bundle_meta["regular_price_idr"],
                            now,
                        ),
                    )
            catalog_payload = {
                "books": exported_catalog,
                "bundles": [bundle_meta],
                "ed25519_pub_b64": "",
            }
            catalog_meta_out.write_text(
                json.dumps(catalog_payload, ensure_ascii=False, indent=2),
                encoding="utf-8",
            )
            print(f"Katalog metadata klien ditulis ke {catalog_meta_out} ({len(exported_catalog)} kitab).")

        if args.sync_flutter:
            _sync_artifacts_to_flutter(
                specs=specs,
                storage_root=cfg.books_storage_dir,
                flutter_root=REPO_ROOT / "ngaji_tahawwulat",
                single_book_mode=single_book_mode,
            )


def _sync_artifacts_to_flutter(
    *,
    specs: list[BookSpec],
    storage_root: Path,
    flutter_root: Path,
    single_book_mode: bool = False,
) -> None:
    """Menyinkronkan 43 kitab gratis, 44 TOC bersih, kunci ter-masking, & indeks gabungan OTS3 ke Flutter."""
    import base64
    import hashlib
    import struct

    books_dst = flutter_root / "assets/books"
    tocs_dst = flutter_root / "assets/tocs"
    samples_dst = flutter_root / "assets/samples"
    idx_out = flutter_root / "assets/data/free_search_v3.otidx"
    keys_out = flutter_root / "lib/services/bundled_free_book_keys.dart"

    books_dst.mkdir(parents=True, exist_ok=True)
    tocs_dst.mkdir(parents=True, exist_ok=True)
    samples_dst.mkdir(parents=True, exist_ok=True)
    idx_out.parent.mkdir(parents=True, exist_ok=True)

    if single_book_mode:
        for spec in specs:
            book_dir = storage_root / spec.book_id
            book_ver = 2
            toc_src = book_dir / f"{spec.book_id}_v{book_ver}_toc.json"
            if toc_src.exists():
                shutil.copy2(toc_src, tocs_dst / f"{spec.book_id}.json")
            if not spec.is_free:
                sample_src = book_dir / f"{spec.book_id}_v{book_ver}_sample.pdf"
                if sample_src.exists():
                    shutil.copy2(sample_src, samples_dst / sample_src.name)
        print(f"Sinkronisasi Flutter (mode kitab tunggal) selesai untuk {[s.book_id for s in specs]}.")
        return

    # Bersihkan berkas usang di assets/books (terutama jaminan syarh_al_usus tidak pernah masuk!)
    for old_f in books_dst.glob("*.otbook"):
        old_f.unlink()

    from app.otbook_crypto import b64u_decode

    key_lines: list[str] = []
    otidx_entries: list[dict[str, Any]] = []
    otidx_blobs: list[bytes] = []
    blob_cursor = 0

    for spec in specs:
        book_dir = storage_root / spec.book_id
        book_ver = 2
        toc_src = book_dir / f"{spec.book_id}_v{book_ver}_toc.json"
        if toc_src.exists():
            shutil.copy2(toc_src, tocs_dst / f"{spec.book_id}.json")

        if not spec.is_free:
            # Salin sampel 30 halaman resmi untuk syarh_al_usus saja
            sample_src = book_dir / f"{spec.book_id}_v{book_ver}_sample.pdf"
            if sample_src.exists():
                shutil.copy2(sample_src, samples_dst / sample_src.name)
            continue

        manifest_src = book_dir / f"{spec.book_id}_v{book_ver}_manifest.secret.json"
        otb_src = book_dir / f"{spec.book_id}_v{book_ver}.otbook"
        if not manifest_src.exists() or not otb_src.exists():
            raise FileNotFoundError(f"Artefak gratis tidak lengkap untuk {spec.book_id}")

        # 1. Salin .otbook terenkripsi gratis
        shutil.copy2(otb_src, books_dst / otb_src.name)

        # 2. Mask CEK sesuai schema BundledFreeBookKeys
        manifest = json.loads(manifest_src.read_text(encoding="utf-8"))
        cek = b64u_decode(manifest["cek_b64"])
        mask = hashlib.sha256(
            f"OT-NTW-FREE-V2:{spec.book_id}:v{book_ver}:dawair-tahawwulat".encode("utf-8")
        ).digest()
        sealed = bytes(cek[i] ^ mask[i % len(mask)] for i in range(len(cek)))
        sealed_b64 = base64.b64encode(sealed).decode("ascii")
        key_lines.append(
            f"    '{spec.book_id}': (version: {book_ver}, sealedB64: '{sealed_b64}'),"
        )

        # 3. Ekstrak irisan biner stream terenkripsi `sse` & `kwic` langsung ke free_search_v3.otidx
        with otb_src.open("rb") as fh:
            prefix = fh.read(28)
            hlen = struct.unpack("<I", prefix[24:28])[0]
            hdr = json.loads(fh.read(hlen).decode("utf-8"))
            streams = hdr["streams"]
            sse_meta = streams["sse"]
            kwic_meta = streams["kwic"]
            fh.seek(int(sse_meta["offset"]))
            sse_blob = fh.read(int(sse_meta["length"]))
            fh.seek(int(kwic_meta["offset"]))
            kwic_blob = fh.read(int(kwic_meta["length"]))

        sse_off = blob_cursor
        sse_len = len(sse_blob)
        blob_cursor += sse_len
        kwic_off = blob_cursor
        kwic_len = len(kwic_blob)
        blob_cursor += kwic_len
        otidx_blobs.append(sse_blob)
        otidx_blobs.append(kwic_blob)
        otidx_entries.append({
            "book_id": spec.book_id,
            "book_version": book_ver,
            "sse_offset": sse_off,
            "sse_length": sse_len,
            "kwic_offset": kwic_off,
            "kwic_length": kwic_len,
        })

    # Tulis bundled_free_book_keys.dart
    dart_lines = [
        "// GENERATED CODE - DO NOT INCLUDE PAID KEYS (syarh_al_usus EXCLUDED BY DESIGN).",
        "import 'dart:convert';",
        "import 'dart:typed_data';",
        "",
        "import 'package:crypto/crypto.dart';",
        "",
        "/// Penyimpan kunci ter-masking KHUSUS 43 kitab gratis (`isFree == true`).",
        "/// Kitab induk berbayar `syarh_al_usus` TIDAK PERNAH ada di sini — wajib lisensi VPS.",
        "abstract final class BundledFreeBookKeys {",
        "  static const Map<String, ({int version, String sealedB64})> _entries = {",
        *key_lines,
        "  };",
        "",
        "  static bool hasKey(String bookId, {int? bookVersion}) {",
        "    final entry = _entries[bookId];",
        "    if (entry == null) return false;",
        "    if (bookVersion != null && entry.version != bookVersion) return false;",
        "    return true;",
        "  }",
        "",
        "  static Uint8List? unwrapFreeBookCek(String bookId, {required int bookVersion}) {",
        "    final entry = _entries[bookId];",
        "    if (entry == null || entry.version != bookVersion) return null;",
        "    final sealed = base64Decode(entry.sealedB64);",
        "    final mask = sha256",
        "        .convert(utf8.encode('OT-NTW-FREE-V2:$bookId:v$bookVersion:dawair-tahawwulat'))",
        "        .bytes;",
        "    final out = Uint8List(sealed.length);",
        "    for (var i = 0; i < sealed.length; i++) {",
        "      out[i] = sealed[i] ^ mask[i % mask.length];",
        "    }",
        "    return out;",
        "  }",
        "}",
    ]
    keys_out.write_text("\n".join(dart_lines), encoding="utf-8")

    # Tulis indeks gabungan terenkripsi free_search_v3.otidx
    idx_header_bytes = json.dumps(otidx_entries, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    with idx_out.open("wb") as fh:
        fh.write(b"OTS3")
        fh.write(struct.pack("<I", len(idx_header_bytes)))
        fh.write(idx_header_bytes)
        for blob in otidx_blobs:
            fh.write(blob)

    print(
        f"Sinkronisasi Flutter selesai: {len(key_lines)} .otbook gratis, {len(specs)} TOC, "
        f"indeks OTS3={idx_out.stat().st_size / (1024 * 1024):.2f} MB."
    )


def b64u_decode_safe_b64(raw: bytes) -> str:
    from app.otbook_crypto import b64u_encode
    return b64u_encode(raw)


if __name__ == "__main__":
    main()
