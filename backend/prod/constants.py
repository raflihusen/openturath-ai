"""Single source of truth for OpenTurath VPS production backend.

Shared across main.py, reaper_worker.py, owner_bot_vps.py, check_notebooklm_health.py,
and reshare_active_and_vip.py to guarantee ZERO DRIFT across all 24 Master Notebooks
centralized under Google Master Account hus180402@gmail.com.
"""
from __future__ import annotations

import datetime
import fcntl
import html
import json
import logging
import math
import os
import re
import sqlite3
import threading
import time
import urllib.error
import urllib.request

logger = logging.getLogger("openturath_constants")

DB_PATH = os.environ.get("OT_DB_PATH", "/home/ubuntu/openturath-backend/prod/openturath_prod.db")
MIDTRANS_ENV_PATH = "/home/ubuntu/openturath-backend/secrets/midtrans.env"
OWNER_BOT_ENV_PATH = "/home/ubuntu/openturath-access/secrets/owner_bot.env"
TELEGRAM_RETRY_QUEUE_PATH = os.environ.get(
    "OT_TELEGRAM_RETRY_QUEUE_PATH",
    "/home/ubuntu/openturath-backend/prod/.telegram_retry_queue.jsonl",
)
VIP_JSON_PATH = "/home/ubuntu/openturath-access/releases/current/shared/vip_emails.json"
PRO_CATALOG_PATH = "/home/ubuntu/openturath-access/secrets/pro_account_master_catalog.json"
NOTEBOOKLM_STORAGE_PATH = "/home/ubuntu/openturath-access/secrets/storage_state.json"
SHARING_ADAPTER_PATH = "/home/ubuntu/openturath-access/releases/current/verified_sharing.py"
SHARING_PYTHON_PATH = "/home/ubuntu/openturath-access/venv/bin/python"
FIREBASE_PROJECT_ID = os.environ.get("FIREBASE_PROJECT_ID", "open-turath")
MASTER_OWNER_EMAIL = "hus180402@gmail.com"

# =============================================================================
# 1. ALL 24 OFFICIAL MASTER NOTEBOOK IDS (CENTRALIZED ON hus180402@gmail.com)
# =============================================================================
OFFICIAL_24_MASTERS: dict[str, dict[str, str]] = {
    "01_FIKIH_SYAFII": {
        "id": "565630db-d4cb-4070-af38-e8cb81d688ea",
        "title": "01 - FIKIH SYAFII (MASTER)",
        "scope": "fiqh_syafii",
    },
    "02_HADITS": {
        "id": "20b333d1-43eb-4ddb-a776-90473931929b",
        "title": "02 - HADITS (MASTER)",
        "scope": "hadits",
    },
    "03_USHUL_FIKIH": {
        "id": "deb27ada-e19b-4a1b-b87e-820f3049d401",
        "title": "03 - USHUL FIKIH (MASTER)",
        "scope": "ushul_fiqh",
    },
    "04_BAHASA_DAN_SASTRA_ARAB": {
        "id": "1ab03f38-c0c4-4636-92fe-5a2e8aa5e40e",
        "title": "04 - BAHASA DAN SASTRA ARAB (MASTER)",
        "scope": "nahwu",
    },
    "05_TAFSIR_DAN_ULUMUL_QURAN": {
        "id": "0f84a81e-9bb4-4b8a-9aae-847f6ad55e7e",
        "title": "05 - TAFSIR DAN ULUMUL QURAN (MASTER)",
        "scope": "tafsir",
    },
    "06.1_AL_MUHAQQIQ": {
        "id": "f9354b96-7664-419c-a1c5-62edd487692c",
        "title": "06.1 - AL-MUHAQQIQ (MASTER)",
        "scope": "fiqh_tahawwulat",
    },
    "06.2_AL_BAYAN": {
        "id": "fc93c87c-b117-4957-852f-ee125b831e0c",
        "title": "06.2 - AL-BAYAN (MASTER)",
        "scope": "fiqh_tahawwulat",
    },
    "06.3_AL_MUKHTABIR": {
        "id": "6f811162-d4c4-4299-9ac1-8130b63e3308",
        "title": "06.3 - AL-MUKHTABIR (MASTER)",
        "scope": "fiqh_tahawwulat",
    },
    "06.4_AL_HABIB": {
        "id": "838be245-2610-4e60-be3e-fd6077426dc4",
        "title": "06.4 - AL-HABIB (MASTER)",
        "scope": "fiqh_tahawwulat",
    },
    "06.5_AL_KHATIB": {
        "id": "b03ea74c-9417-448a-934d-c1d4c67602ac",
        "title": "06.5 - AL-KHATIB (MASTER)",
        "scope": "fiqh_tahawwulat",
    },
    "07_TARIKH_DAN_SIRAH_NABAWIYYAH": {
        "id": "0b3fe87e-9fbe-4a3a-84f1-9cf2090a58f0",
        "title": "07 - TARIKH DAN SIRAH NABAWIYYAH (MASTER)",
        "scope": "tarikh",
    },
    "08_FIKIH_MUQARAN_DAN_UMUM": {
        "id": "19788f89-ea20-4477-8f66-e46d245cdba9",
        "title": "08 - FIKIH MUQARAN DAN UMUM (MASTER KONSOLIDASI ZERO-LOSS)",
        "scope": "fiqh_muqaran",
    },
    "09_FATAWA_DAN_MASAIL_FIQHIYYAH": {
        "id": "04eab3d3-a952-4d51-a8bc-92e6ae4bb6a8",
        "title": "09 - FATAWA & MASAIL FIQHIYYAH (MASTER)",
        "scope": "fiqh",
    },
    "10_SYARAH_HADITS": {
        "id": "bee47a12-217a-48d3-b8ca-d83059586e79",
        "title": "10 - SYARAH HADITS (MASTER)",
        "scope": "hadits",
    },
    "11_FIKIH_HANAFI": {
        "id": "150c3d7b-d482-4ff0-9ae3-6a5767a84b20",
        "title": "11 - FIKIH HANAFI (MASTER)",
        "scope": "fiqh_hanafi",
    },
    "12_FIKIH_MALIKI": {
        "id": "88d9e63e-b7a0-4d85-a406-f79482c95238",
        "title": "12 - FIKIH MALIKI (MASTER)",
        "scope": "fiqh_maliki",
    },
    "13_FIKIH_HANBALI": {
        "id": "a3b8c4e3-01a8-47e1-bea3-47ce195f0bfd",
        "title": "13 - FIKIH HANBALI (MASTER)",
        "scope": "fiqh_hanbali",
    },
    "14_TASAWWUF_DAN_ADZKAR": {
        "id": "1e306cb3-14f4-4bd4-b652-559b1447f1a2",
        "title": "14 - TASAWWUF DAN ADZKAR (MASTER KONSOLIDASI ZERO-LOSS)",
        "scope": "tasawwuf",
    },
    "15_TAJWID_DAN_QIRAAT": {
        "id": "ce341050-11f3-44a0-94d3-abcde2ea0024",
        "title": "15 - TAJWID DAN QIRAAT (MASTER)",
        "scope": "tafsir",
    },
    "16_QAWAID_FIQHIYYAH": {
        "id": "06dd4666-de4f-4faf-b60c-a800c166da1e",
        "title": "16 - QAWAID FIQHIYYAH (MASTER)",
        "scope": "qawaid_fiqhiyyah",
    },
    "17_MUSTHALAH_DAN_ULUMUL_HADITS": {
        "id": "45eacec4-a35f-4950-8719-9dff8459f9c2",
        "title": "17 - MUSTHALAH DAN ULUMUL HADITS (MASTER KONSOLIDASI ZERO-LOSS)",
        "scope": "hadits",
    },
    "18_AQIDAH_DAN_USHULUDDIN": {
        "id": "4387f271-fdae-43af-945d-f5de31170b40",
        "title": "18 - AQIDAH DAN USHULUDDIN (MASTER KONSOLIDASI ZERO-LOSS)",
        "scope": "aqidah",
    },
    "19_THABAQAT_DAN_TARAJIM_RIJAL": {
        "id": "09bf9e55-0096-43b4-aaed-634c96430d35",
        "title": "19 - THABAQAT DAN TARAJIM RIJAL (MASTER KONSOLIDASI ZERO-LOSS)",
        "scope": "tarikh",
    },
    "26_BIBLIOGRAFI_DAN_FAHARIS": {
        "id": "d0bfade2-f397-45cd-945b-13f738b791e8",
        "title": "26 - BIBLIOGRAFI DAN FAHARIS (MASTER)",
        "scope": "bibliografi_faharis",
    },
}

# Full agent/entity alias -> Master Notebook ID mapping (all 24 disciplines, verified on hus180402@gmail.com)
# NOTE: Virtual bundle IDs (all_specialists, all_disciplines, all_ai, all_access) are NEVER mapped here.
MASTER_NOTEBOOK_IDS: dict[str, str] = {
    # 01 Fikih Syafi'i
    "fiqh_syafii": "565630db-d4cb-4070-af38-e8cb81d688ea",
    "fiqh_syafii_muhaqqiq": "565630db-d4cb-4070-af38-e8cb81d688ea",
    "01_fikih_syafii": "565630db-d4cb-4070-af38-e8cb81d688ea",
    "fikih_syafii": "565630db-d4cb-4070-af38-e8cb81d688ea",
    "fikih-syafii": "565630db-d4cb-4070-af38-e8cb81d688ea",
    "fikih-syafii-muhaqqiq": "565630db-d4cb-4070-af38-e8cb81d688ea",
    # 02 Hadits
    "hadits": "20b333d1-43eb-4ddb-a776-90473931929b",
    "02_hadits": "20b333d1-43eb-4ddb-a776-90473931929b",
    "hadits_muhaqqiq": "20b333d1-43eb-4ddb-a776-90473931929b",
    "hadits_takhrij": "20b333d1-43eb-4ddb-a776-90473931929b",
    "hadits-nabawi": "20b333d1-43eb-4ddb-a776-90473931929b",
    # 03 Ushul Fikih
    "ushul_fiqh": "deb27ada-e19b-4a1b-b87e-820f3049d401",
    "ushul-fiqh": "deb27ada-e19b-4a1b-b87e-820f3049d401",
    "03_ushul_fikih": "deb27ada-e19b-4a1b-b87e-820f3049d401",
    "ushul_muhaqqiq": "deb27ada-e19b-4a1b-b87e-820f3049d401",
    "usul_maqashid": "deb27ada-e19b-4a1b-b87e-820f3049d401",
    "usul_istinbath": "deb27ada-e19b-4a1b-b87e-820f3049d401",
    # 04 Bahasa dan Sastra Arab
    "nahwu": "1ab03f38-c0c4-4636-92fe-5a2e8aa5e40e",
    "nahwu_sharaf": "1ab03f38-c0c4-4636-92fe-5a2e8aa5e40e",
    "nahwu_sharaf_muerib": "1ab03f38-c0c4-4636-92fe-5a2e8aa5e40e",
    "nahwu_sharaf_tashrif": "1ab03f38-c0c4-4636-92fe-5a2e8aa5e40e",
    "nahwu-sharaf-muerib": "1ab03f38-c0c4-4636-92fe-5a2e8aa5e40e",
    "nahwu-sharaf-tashrif": "1ab03f38-c0c4-4636-92fe-5a2e8aa5e40e",
    "bahasa_arab": "1ab03f38-c0c4-4636-92fe-5a2e8aa5e40e",
    "04_bahasa_dan_sastra_arab": "1ab03f38-c0c4-4636-92fe-5a2e8aa5e40e",
    "lughah_nahwu": "1ab03f38-c0c4-4636-92fe-5a2e8aa5e40e",
    "lughah_sharaf": "1ab03f38-c0c4-4636-92fe-5a2e8aa5e40e",
    "lughah_balaghah": "1ab03f38-c0c4-4636-92fe-5a2e8aa5e40e",
    "lughah_mujam": "1ab03f38-c0c4-4636-92fe-5a2e8aa5e40e",
    # 05 Tafsir & Ulumul Qur'an
    "tafsir": "0f84a81e-9bb4-4b8a-9aae-847f6ad55e7e",
    "05_tafsir_dan_ulumul_quran": "0f84a81e-9bb4-4b8a-9aae-847f6ad55e7e",
    "tafsir_muhaqqiq": "0f84a81e-9bb4-4b8a-9aae-847f6ad55e7e",
    "tafsir_ahkam": "0f84a81e-9bb4-4b8a-9aae-847f6ad55e7e",
    "tafsir_matsur": "0f84a81e-9bb4-4b8a-9aae-847f6ad55e7e",
    "tafsir_ulumul_quran": "0f84a81e-9bb4-4b8a-9aae-847f6ad55e7e",
    # 06.1 - 06.5 Fikih Tahawwulat (5 specialists on hus180402@gmail.com)
    "fiqh_tahawwulat": "f9354b96-7664-419c-a1c5-62edd487692c",
    "fiqh_tahawwulat_muhaqqiq": "f9354b96-7664-419c-a1c5-62edd487692c",
    "06.1_al_muhaqqiq": "f9354b96-7664-419c-a1c5-62edd487692c",
    "fikih-tahawwulat-muhaqqiq": "f9354b96-7664-419c-a1c5-62edd487692c",
    "fiqh_tahawwulat_bayan": "fc93c87c-b117-4957-852f-ee125b831e0c",
    "06.2_al_bayan": "fc93c87c-b117-4957-852f-ee125b831e0c",
    "fikih-tahawwulat-bayan": "fc93c87c-b117-4957-852f-ee125b831e0c",
    "fiqh_tahawwulat_mukhtabir": "6f811162-d4c4-4299-9ac1-8130b63e3308",
    "06.3_al_mukhtabir": "6f811162-d4c4-4299-9ac1-8130b63e3308",
    "fikih-tahawwulat-mukhtabir": "6f811162-d4c4-4299-9ac1-8130b63e3308",
    "fiqh_tahawwulat_habib": "838be245-2610-4e60-be3e-fd6077426dc4",
    "06.4_al_habib": "838be245-2610-4e60-be3e-fd6077426dc4",
    "fikih-tahawwulat-habib": "838be245-2610-4e60-be3e-fd6077426dc4",
    "fiqh_tahawwulat_khatib": "b03ea74c-9417-448a-934d-c1d4c67602ac",
    "06.5_al_khatib": "b03ea74c-9417-448a-934d-c1d4c67602ac",
    "fikih-tahawwulat-khatib": "b03ea74c-9417-448a-934d-c1d4c67602ac",
    # 07 Tarikh & Sirah
    "tarikh": "0b3fe87e-9fbe-4a3a-84f1-9cf2090a58f0",
    "07_tarikh_dan_sirah_nabawiyyah": "0b3fe87e-9fbe-4a3a-84f1-9cf2090a58f0",
    "tarikh_khulafa": "0b3fe87e-9fbe-4a3a-84f1-9cf2090a58f0",
    "sirah": "0b3fe87e-9fbe-4a3a-84f1-9cf2090a58f0",
    # 08 Fikih Muqaran & Umum
    "fiqh_muqaran": "19788f89-ea20-4477-8f66-e46d245cdba9",
    "fiqh_muqaran_muhaqqiq": "19788f89-ea20-4477-8f66-e46d245cdba9",
    "08_fikih_muqaran_dan_umum": "19788f89-ea20-4477-8f66-e46d245cdba9",
    "08_fikih_muqaran": "19788f89-ea20-4477-8f66-e46d245cdba9",
    "fikih-muqaran": "19788f89-ea20-4477-8f66-e46d245cdba9",
    # 09 Fatawa & Masail Fiqhiyyah
    "fiqh": "04eab3d3-a952-4d51-a8bc-92e6ae4bb6a8",
    "fatawa": "04eab3d3-a952-4d51-a8bc-92e6ae4bb6a8",
    "fatawa_masail": "04eab3d3-a952-4d51-a8bc-92e6ae4bb6a8",
    "fatawa_dan_masail": "04eab3d3-a952-4d51-a8bc-92e6ae4bb6a8",
    "09_fatawa_dan_masail_fiqhiyyah": "04eab3d3-a952-4d51-a8bc-92e6ae4bb6a8",
    # 10 Syarah Hadits
    "syarah_hadits": "bee47a12-217a-48d3-b8ca-d83059586e79",
    "syarah-hadits": "bee47a12-217a-48d3-b8ca-d83059586e79",
    "hadits_syarah": "bee47a12-217a-48d3-b8ca-d83059586e79",
    "10_syarah_hadits": "bee47a12-217a-48d3-b8ca-d83059586e79",
    # 11 Fikih Hanafi
    "fiqh_hanafi": "150c3d7b-d482-4ff0-9ae3-6a5767a84b20",
    "fiqh_hanafi_muhaqqiq": "150c3d7b-d482-4ff0-9ae3-6a5767a84b20",
    "11_fikih_hanafi": "150c3d7b-d482-4ff0-9ae3-6a5767a84b20",
    "fikih-hanafi": "150c3d7b-d482-4ff0-9ae3-6a5767a84b20",
    # 12 Fikih Maliki
    "fiqh_maliki": "88d9e63e-b7a0-4d85-a406-f79482c95238",
    "fiqh_maliki_muhaqqiq": "88d9e63e-b7a0-4d85-a406-f79482c95238",
    "12_fikih_maliki": "88d9e63e-b7a0-4d85-a406-f79482c95238",
    "fikih-maliki": "88d9e63e-b7a0-4d85-a406-f79482c95238",
    # 13 Fikih Hanbali
    "fiqh_hanbali": "a3b8c4e3-01a8-47e1-bea3-47ce195f0bfd",
    "fiqh_hanbali_muhaqqiq": "a3b8c4e3-01a8-47e1-bea3-47ce195f0bfd",
    "fiqh_hambali": "a3b8c4e3-01a8-47e1-bea3-47ce195f0bfd",
    "13_fikih_hanbali": "a3b8c4e3-01a8-47e1-bea3-47ce195f0bfd",
    "fikih-hanbali": "a3b8c4e3-01a8-47e1-bea3-47ce195f0bfd",
    # 14 Tasawwuf & Adzkar
    "tasawwuf": "1e306cb3-14f4-4bd4-b652-559b1447f1a2",
    "14_tasawwuf_dan_adzkar": "1e306cb3-14f4-4bd4-b652-559b1447f1a2",
    "tasawwuf_ihya": "1e306cb3-14f4-4bd4-b652-559b1447f1a2",
    "tasawwuf_adab": "1e306cb3-14f4-4bd4-b652-559b1447f1a2",
    "tasawwuf_adzkar": "1e306cb3-14f4-4bd4-b652-559b1447f1a2",
    "habib_umar": "3e4e3e92-a31b-49c9-b9a5-4c7217d86a6e",
    "imam_ghazali": "1e306cb3-14f4-4bd4-b652-559b1447f1a2",
    # 15 Tajwid & Qiraat
    "tajwid_qiraat": "ce341050-11f3-44a0-94d3-abcde2ea0024",
    "tajwid": "ce341050-11f3-44a0-94d3-abcde2ea0024",
    "qiraat": "ce341050-11f3-44a0-94d3-abcde2ea0024",
    "15_tajwid_dan_qiraat": "ce341050-11f3-44a0-94d3-abcde2ea0024",
    # 16 Qawaid Fiqhiyyah
    "qawaid_fiqhiyyah": "06dd4666-de4f-4faf-b60c-a800c166da1e",
    "qawaid": "06dd4666-de4f-4faf-b60c-a800c166da1e",
    "usul_qawaid": "06dd4666-de4f-4faf-b60c-a800c166da1e",
    "16_qawaid_fiqhiyyah": "06dd4666-de4f-4faf-b60c-a800c166da1e",
    # 17 Musthalah & Ulumul Hadits
    "musthalah_hadits": "45eacec4-a35f-4950-8719-9dff8459f9c2",
    "musthalah": "45eacec4-a35f-4950-8719-9dff8459f9c2",
    "hadits_ilal": "45eacec4-a35f-4950-8719-9dff8459f9c2",
    "17_musthalah_dan_ulumul_hadits": "45eacec4-a35f-4950-8719-9dff8459f9c2",
    # 18 Aqidah & Ushuluddin
    "aqidah": "4387f271-fdae-43af-945d-f5de31170b40",
    "aqidah_kalam": "4387f271-fdae-43af-945d-f5de31170b40",
    "aqidah_ushuluddin": "4387f271-fdae-43af-945d-f5de31170b40",
    "ushuluddin": "4387f271-fdae-43af-945d-f5de31170b40",
    "18_aqidah_dan_ushuluddin": "4387f271-fdae-43af-945d-f5de31170b40",
    # 19 Thabaqat & Tarajim Rijal
    "thabaqat_rijal": "09bf9e55-0096-43b4-aaed-634c96430d35",
    "thabaqat": "09bf9e55-0096-43b4-aaed-634c96430d35",
    "rijal": "09bf9e55-0096-43b4-aaed-634c96430d35",
    "tarikh_thabaqat": "09bf9e55-0096-43b4-aaed-634c96430d35",
    "19_thabaqat_dan_tarajim_rijal": "09bf9e55-0096-43b4-aaed-634c96430d35",
    # 26 Bibliografi & Faharis
    "bibliografi_faharis": "d0bfade2-f397-45cd-945b-13f738b791e8",
    "bibliografi": "d0bfade2-f397-45cd-945b-13f738b791e8",
    "faharis": "d0bfade2-f397-45cd-945b-13f738b791e8",
    "26_bibliografi_dan_faharis": "d0bfade2-f397-45cd-945b-13f738b791e8",
}

# Reverse map: verified Master Notebook ID -> canonical entity name
MASTER_ID_TO_ENTITY: dict[str, str] = {
    info["id"]: entity for entity, info in OFFICIAL_24_MASTERS.items()
}

# Canonical Master IDs per module (used for GRANTING / SHARING — verified hus180402 ONLY!)
MODULE_SHARE_NOTEBOOKS: dict[str, list[tuple[str, str]]] = {
    "fiqh_syafii": [
        ("01_FIKIH_SYAFII", "565630db-d4cb-4070-af38-e8cb81d688ea"),
    ],
    "fiqh_tahawwulat": [
        ("06.1_AL_MUHAQQIQ", "f9354b96-7664-419c-a1c5-62edd487692c"),
        ("06.2_AL_BAYAN", "fc93c87c-b117-4957-852f-ee125b831e0c"),
        ("06.3_AL_MUKHTABIR", "6f811162-d4c4-4299-9ac1-8130b63e3308"),
        ("06.4_AL_HABIB", "838be245-2610-4e60-be3e-fd6077426dc4"),
        ("06.5_AL_KHATIB", "b03ea74c-9417-448a-934d-c1d4c67602ac"),
    ],
    "hadits": [
        ("02_HADITS", "20b333d1-43eb-4ddb-a776-90473931929b"),
        ("10_SYARAH_HADITS", "bee47a12-217a-48d3-b8ca-d83059586e79"),
        ("17_MUSTHALAH_DAN_ULUMUL_HADITS", "45eacec4-a35f-4950-8719-9dff8459f9c2"),
    ],
    "ushul_fiqh": [
        ("03_USHUL_FIKIH", "deb27ada-e19b-4a1b-b87e-820f3049d401"),
    ],
    "qawaid_fiqhiyyah": [
        ("16_QAWAID_FIQHIYYAH", "06dd4666-de4f-4faf-b60c-a800c166da1e"),
    ],
    "nahwu": [
        ("04_BAHASA_DAN_SASTRA_ARAB", "1ab03f38-c0c4-4636-92fe-5a2e8aa5e40e"),
    ],
    "tafsir": [
        ("05_TAFSIR_DAN_ULUMUL_QURAN", "0f84a81e-9bb4-4b8a-9aae-847f6ad55e7e"),
        ("15_TAJWID_DAN_QIRAAT", "ce341050-11f3-44a0-94d3-abcde2ea0024"),
    ],
    "tarikh": [
        ("07_TARIKH_DAN_SIRAH_NABAWIYYAH", "0b3fe87e-9fbe-4a3a-84f1-9cf2090a58f0"),
        ("19_THABAQAT_DAN_TARAJIM_RIJAL", "09bf9e55-0096-43b4-aaed-634c96430d35"),
    ],
    "fiqh_muqaran": [
        ("08_FIKIH_MUQARAN_DAN_UMUM", "19788f89-ea20-4477-8f66-e46d245cdba9"),
    ],
    "fiqh": [
        ("09_FATAWA_DAN_MASAIL_FIQHIYYAH", "04eab3d3-a952-4d51-a8bc-92e6ae4bb6a8"),
    ],
    "fiqh_hanafi": [
        ("11_FIKIH_HANAFI", "150c3d7b-d482-4ff0-9ae3-6a5767a84b20"),
    ],
    "fiqh_maliki": [
        ("12_FIKIH_MALIKI", "88d9e63e-b7a0-4d85-a406-f79482c95238"),
    ],
    "fiqh_hanbali": [
        ("13_FIKIH_HANBALI", "a3b8c4e3-01a8-47e1-bea3-47ce195f0bfd"),
    ],
    "tasawwuf": [
        ("14_TASAWWUF_DAN_ADZKAR", "1e306cb3-14f4-4bd4-b652-559b1447f1a2"),
    ],
    "aqidah": [
        ("18_AQIDAH_DAN_USHULUDDIN", "4387f271-fdae-43af-945d-f5de31170b40"),
    ],
    "bibliografi_faharis": [
        ("26_BIBLIOGRAFI_DAN_FAHARIS", "d0bfade2-f397-45cd-945b-13f738b791e8"),
    ],
}

# 6 currently open OTA Master IDs (required to pass healthcheck)
ALL_ACTIVE_MASTER_IDS: list[str] = [
    "565630db-d4cb-4070-af38-e8cb81d688ea",  # 01_FIKIH_SYAFII
    "f9354b96-7664-419c-a1c5-62edd487692c",  # 06.1_AL_MUHAQQIQ
    "fc93c87c-b117-4957-852f-ee125b831e0c",  # 06.2_AL_BAYAN
    "6f811162-d4c4-4299-9ac1-8130b63e3308",  # 06.3_AL_MUKHTABIR
    "838be245-2610-4e60-be3e-fd6077426dc4",  # 06.4_AL_HABIB
    "b03ea74c-9417-448a-934d-c1d4c67602ac",  # 06.5_AL_KHATIB
]

# Full list of all 24 official Master IDs on hus180402@gmail.com
ALL_24_MASTER_IDS: list[str] = [info["id"] for info in OFFICIAL_24_MASTERS.values()]

# Legacy IDs tracked ONLY by Reaper for expired revocation cleanup
# (Explicitly includes f9354b96, fc93c87c, 6f811162, 838be245, b03ea74c, dc7ee7e4, c89d09ca, etc.)
LEGACY_REVOKE_NOTEBOOKS: dict[str, list[str]] = {
    "fiqh_syafii": [
        "c89d09ca-4b48-4000-a98d-59e532607fb6",
        "6f42cb8a-4fd2-415b-9df3-37664e97c36b",
        "334e7b83-b044-4a56-bf2f-3b93b025216f",
        "6f42cb8a-79cc-429b-89c5-9a96561f8f4d",
        "334e7b83-0e76-4787-a1d6-314642a35862",
    ],
    "fiqh_tahawwulat": [
        "f9354b96-7664-419c-a1c5-62edd487692c",
        "fc93c87c-b117-4957-852f-ee125b831e0c",
        "fc93c87c-b117-4957-852f-e8894451000b",
        "6f811162-d4c4-4299-9ac1-8130b63e3308",
        "6f811162-d4c4-4299-9ac1-893f185ef3a1",
        "838be245-2610-4e60-be3e-fd6077426dc4",
        "838be245-2610-4e60-be3e-f14d952673a5",
        "b03ea74c-9417-448a-934d-c1d4c67602ac",
        "b03ea74c-9417-448a-934d-cf9640360a0a",
        "dc7ee7e4-f4ad-4db6-9cd0-0013727abbe4",
        "483d0291-0a70-411c-bff0-f1ea4b83b2fd",
        "ac61a7a0-87e7-42a5-a30f-980ff74a78d8",
        "6673e79a-7156-42e1-b116-bc1653a32094",
        "1288e413-9569-47a3-892f-64008e53c1e8",
    ],
    "hadits": [
        "725aba10-1b68-474b-8079-f0f93237a115",
        "c0df829e-db5d-416a-88d8-4f934ce5e8ef",
        "9da436c8-f9b7-4e8b-a51f-d798a31892a7",
        "b9626501-538c-4358-a44f-6731eaec50b6",
        "bee47a12-217a-48d3-b8ca-dc124ebbf7ec",
        "27c104b7-e8aa-40a9-b9dd-ad4741b2d515",
        "d577b5bc-97f3-4ff5-9810-9c4c5bbeec95",
        "d577b5bc-97f3-4ff5-9810-9bca02170a48",
        "af26bf8f-4429-4d2f-9cf0-17bcc835fb86",
    ],
    "ushul_fiqh": [
        "35cc555e-3d6c-43fd-ae82-6a06cd107899",
        "70750dab-a3e4-471c-82b3-f66d482270e5",
        "6009f2ee-6328-497d-b74e-4276834caa94",
        "6ab6dae8-0067-435a-85ca-b6bd4e17dd12",
        "06dd4666-de4f-4faf-b60c-a11394c8b6b0",
    ],
    "nahwu": [
        "35948e7e-f415-420b-afc0-82d2bb243c3b",
        "1ae6ae57-53f0-4ce2-a2be-c324e03abb83",
        "15bc4cef-4b94-4241-b05a-d50a586bde06",
    ],
    "tafsir": [
        "45463af7-4563-4a46-a750-5d3db4873ea5",
        "0364032d-3cb9-4b4e-bf5c-b0bf72f134f6",
        "f15bd838-dac9-415b-bd40-fef3da1355d4",
        "df92cc50-1106-4221-8748-1663f00fa7fe",
        "ce341050-11f3-44a0-94d3-ae3f120713b1",
    ],
    "tarikh": [
        "94d49b05-e0b6-4ea2-9b7d-7c75f8edca75",
        "0b3fe87e-9fbe-4a3a-84f1-9f20e4b2d18d",
        "f7b8e849-6ea9-4274-983a-482a5c48b261",
        "59fd5420-7392-4d58-825a-02b87bade32d",
    ],
    "fiqh_muqaran": [
        "890bec2a-f50b-47c4-9a81-3d11647b46db",
        "890bec2a-f50b-47c4-9a81-37f293b16cf2",
        "66ed9863-e177-43a9-a1a4-25fb953520a7",
    ],
    "fiqh": [
        "45a2043c-4617-42a7-9f00-fbc2138def48",
        "04eab3d3-a952-4d51-a8bc-9f79c2941b9a",
    ],
    "fiqh_hanafi": [
        "063ddf96-61a5-46c7-a6ae-5b9eb8bddb6b",
        "150c3d7b-d482-4ff0-9ae3-6677f502c4fc",
    ],
    "fiqh_maliki": [
        "cc152334-e7d2-44ac-bb14-65e70d893b40",
        "88d9e63e-b7a0-4d85-a406-fcbb3188d30e",
    ],
    "fiqh_hanbali": [
        "45f6ccdd-d3e5-4ca7-96cb-4f905d3cde3e",
        "a3b8c4e3-01a8-47e1-bea3-4318c6448be4",
    ],
    "tasawwuf": [
        "f80add45-4a51-417e-89dc-f2bd3c9be298",
        "f80add45-4a51-417e-89dc-f9f257d07997",
        "9a9902ff-ff0a-4696-845b-a809a69db84b",
    ],
    "aqidah": [
        "bc6bad2e-7ed9-4fb2-974d-e649d8073368",
        "bc6bad2e-7ed9-4fb2-974d-ecf7f1d431be",
        "d4807af1-1c3b-4ffd-b9b8-a944b2f8c5bd",
    ],
    "bibliografi_faharis": [
        "d35f7598-076a-4c91-8ccf-9dc1aa1b0e7d",
        "d0bfade2-f397-45cd-945b-1c5fa7848f5a",
    ],
}

# =============================================================================
# 2. OTA ACTIVE AGENTS & PRICING TABLE (SERVER AUTHORITATIVE)
# =============================================================================
OTA_REVISION = "ota-20261122-prod-pricing-v2"

ACTIVE_AGENT_IDS: list[str] = [
    "fiqh_tahawwulat",
    "fiqh_tahawwulat_muhaqqiq",
    "fiqh_tahawwulat_bayan",
    "fiqh_tahawwulat_mukhtabir",
    "fiqh_tahawwulat_habib",
    "fiqh_tahawwulat_khatib",
    "fiqh_syafii",
    "fiqh_syafii_muhaqqiq",
    "fiqh_hanafi",
    "fiqh_hanafi_muhaqqiq",
    "fiqh_maliki",
    "fiqh_maliki_muhaqqiq",
    "fiqh_hanbali",
    "fiqh_hanbali_muhaqqiq",
    "fiqh_muqaran",
    "fiqh_muqaran_muhaqqiq",
    "hadits",
    "hadits_muhaqqiq",
    "tafsir",
    "tafsir_muhaqqiq",
    "ushul_fiqh",
    "ushul_muhaqqiq",
    "nahwu_sharaf",
    "nahwu_sharaf_muerib",
    "nahwu_sharaf_tashrif",
    "aqidah",
    "tarikh",
    "tasawwuf",
    "tajwid_qiraat",
    "musthalah_hadits",
    "syarah_hadits",
    "thabaqat_rijal",
    "fatawa_masail",
    "qawaid_fiqhiyyah",
    "bibliografi_faharis",
]

ALL_SPECIALISTS_SCOPES: frozenset[str] = frozenset({
    "all_specialists",
    "all_disciplines",
    "semua_ai_non_tahawwulat",
})

ALL_AI_SCOPES: frozenset[str] = frozenset({
    "all_ai",
    "all_access",
    "maktabah_all",
})

VIRTUAL_BUNDLE_IDS: frozenset[str] = ALL_SPECIALISTS_SCOPES | ALL_AI_SCOPES

ACTIVE_AGENT_ID_SET: set[str] = set(ACTIVE_AGENT_IDS) | set(MASTER_NOTEBOOK_IDS.keys()) | set(VIRTUAL_BUNDLE_IDS)

SPECIALIST_SCOPES: tuple[str, ...] = (
    "fiqh_syafii",
    "fiqh_hanafi",
    "fiqh_maliki",
    "fiqh_hanbali",
    "fiqh_muqaran",
    "hadits",
    "tafsir",
    "ushul_fiqh",
    "nahwu",
    "aqidah",
    "tarikh",
    "tasawwuf",
    "tajwid_qiraat",
    "musthalah_hadits",
    "syarah_hadits",
    "thabaqat_rijal",
    "qawaid_fiqhiyyah",
    "bibliografi_faharis",
    "fiqh",
)

OPEN_CHECKOUT_SCOPES: set[str] = {
    "fiqh_tahawwulat",
    "all_specialists",
    "all_ai",
    *SPECIALIST_SCOPES,
}

_SPECIALIST_DEFAULT_PLANS: dict[str, dict[str, int]] = {
    "tholib_1m": {"months": 1, "amount": 49000, "regularAmount": 300000},
    "tholib_6m": {"months": 6, "amount": 249000, "regularAmount": 1200000},
    "bahits_1y": {"months": 12, "amount": 499000, "regularAmount": 2400000},
}

SERVER_PRICING: dict[str, dict[str, dict[str, int]]] = {
    "fiqh_tahawwulat": {
        "tholib_1m": {"months": 1, "amount": 299000, "regularAmount": 1000000},
        "tholib_6m": {"months": 6, "amount": 1499000, "regularAmount": 2995000},
        "bahits_1y": {"months": 12, "amount": 1999000, "regularAmount": 4995000},
    },
    "all_specialists": {
        "tholib_1m": {"months": 1, "amount": 299000, "regularAmount": 1000000},
        "tholib_6m": {"months": 6, "amount": 1299000, "regularAmount": 2995000},
        "bahits_1y": {"months": 12, "amount": 1799000, "regularAmount": 4995000},
    },
    "all_ai": {
        "tholib_1m": {"months": 1, "amount": 499000, "regularAmount": 1500000},
        "tholib_6m": {"months": 6, "amount": 2499000, "regularAmount": 4995000},
        "bahits_1y": {"months": 12, "amount": 3999000, "regularAmount": 7995000},
    },
    **{scope: {p: dict(v) for p, v in _SPECIALIST_DEFAULT_PLANS.items()} for scope in SPECIALIST_SCOPES},
}

PLAN_DURATION_DAYS: dict[str, int] = {
    "tholib_1m": 30,
    "tholib_6m": 180,
    "bahits_1y": 365,
}

# =============================================================================
# 3. SACRED VIP LAW (ABSOLUTE IMMUNITY FROM REAPER / SYNC REVOCATION)
# =============================================================================
STATIC_VIP_WHITELIST: frozenset[str] = frozenset({
    "hus180402@gmail.com",
    "ramah@ptct.net",
    "raflimaulan@gmail.com",
    "mas.raflihusen@gmail.com",
    "udinvoldigoad05@gmail.com",
    "prilatief@gmail.com",
    "alkhateeb23@gmail.com",
    "omarasb1441@gmail.com",
    "mohammedhalahdal@gmail.com",
    "alshykhkmalbahrmz@gmail.com",
    "ali.bafdhl36@gmail.com",
    "alhamodi65@gmail.com",
    "abualgilani2024@gmail.com",
    "abo.omar5539@gmail.com",
    "ahobh4241@gmail.com",
    "omar739037802@gmail.com",
    "yasser110271@gmail.com",
    "altasbdalrqyb@gmail.com",
    "apap77018@gmail.com",
    "macbookairm1ku@gmail.com",
    "macbookai1m1ku@gmail.com",
    "atinrahmak@gmail.com",
    "abdollah.aljelani@gmail.com",
    "rwhmain@gmail.com",
})

VIP_ROLES: frozenset[str] = frozenset({"vip", "admin", "guru", "special"})


def load_env_file(path: str) -> dict[str, str]:
    env: dict[str, str] = {}
    if os.path.exists(path):
        try:
            with open(path, "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if line and not line.startswith("#") and "=" in line:
                        k, v = line.split("=", 1)
                        env[k.strip()] = v.strip().strip('"').strip("'")
        except Exception as e:
            logger.error("Failed reading env file %s: %s", path, e)
    return env


def get_midtrans_server_key() -> str:
    env_key = os.environ.get("MIDTRANS_PRODUCTION_SERVER_KEY") or os.environ.get("MIDTRANS_SERVER_KEY")
    if env_key and env_key.strip():
        return env_key.strip()
    cfg = load_env_file(MIDTRANS_ENV_PATH)
    key = (cfg.get("MIDTRANS_PRODUCTION_SERVER_KEY") or cfg.get("MIDTRANS_SERVER_KEY") or "").strip()
    if not key:
        raise RuntimeError("MIDTRANS_PRODUCTION_SERVER_KEY is not configured in environment or secrets/midtrans.env")
    return key


def get_midtrans_webhook_keys() -> list[str]:
    keys: list[str] = []
    try:
        primary = get_midtrans_server_key()
        if primary:
            keys.append(primary)
    except Exception:
        pass
    cfg = load_env_file(MIDTRANS_ENV_PATH)
    for raw in (
        os.environ.get("MIDTRANS_WEBHOOK_SERVER_KEY", ""),
        cfg.get("MIDTRANS_WEBHOOK_SERVER_KEY", ""),
        os.environ.get("MIDTRANS_WEBHOOK_SIGNING_KEYS", ""),
        cfg.get("MIDTRANS_WEBHOOK_SIGNING_KEYS", ""),
    ):
        for part in str(raw or "").split(","):
            k = part.strip()
            if k and k not in keys:
                keys.append(k)
    if not keys:
        raise RuntimeError("No Midtrans webhook verification keys configured")
    return keys


def parse_iso_utc(val: str | None) -> datetime.datetime | None:
    if not val or not isinstance(val, str):
        return None
    s = val.strip()
    if not s:
        return None
    if s.endswith("Z"):
        s = s[:-1] + "+00:00"
    try:
        dt = datetime.datetime.fromisoformat(s)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=datetime.timezone.utc)
        return dt.astimezone(datetime.timezone.utc)
    except Exception:
        return None


def normalize_canonical_scope(agent_or_scope: str | None) -> str:
    raw = (agent_or_scope or "").strip().lower()
    if not raw:
        return ""
    if raw in ALL_AI_SCOPES:
        return "all_ai"
    if raw in ALL_SPECIALISTS_SCOPES:
        return "all_specialists"
    if "tahawwulat" in raw or raw.startswith("06.") or raw in {
        "06_fikih_tahawwulat", "al_muhaqqiq", "al_bayan", "al_mukhtabir", "al_habib", "al_khatib"
    }:
        return "fiqh_tahawwulat"
    if "syafii" in raw or raw in {"01_fikih_syafii", "fikih_syafii", "fikih-syafii", "fikih-syafii-muhaqqiq"}:
        return "fiqh_syafii"
    if raw in {
        "nahwu", "nahwu_sharaf", "nahwu_sharaf_muerib", "nahwu_sharaf_tashrif",
        "nahwu-sharaf-muerib", "nahwu-sharaf-tashrif",
        "bahasa_arab", "04_bahasa_dan_sastra_arab",
        "lughah_nahwu", "lughah_sharaf", "lughah_balaghah", "lughah_mujam",
    }:
        return "nahwu"
    if raw in {
        "hadits", "hadits_muhaqqiq", "hadits_takhrij", "hadits_syarah", "hadits_ilal",
        "hadits-nabawi", "syarah_hadits", "syarah-hadits",
        "musthalah_hadits", "musthalah",
        "02_hadits", "10_syarah_hadits", "17_musthalah_dan_ulumul_hadits",
    }:
        return "hadits"
    if raw in {"qawaid_fiqhiyyah", "qawaid", "usul_qawaid", "16_qawaid_fiqhiyyah"}:
        return "qawaid_fiqhiyyah"
    if raw in {
        "ushul_fiqh", "ushul-fiqh", "ushul_muhaqqiq", "usul_maqashid", "usul_istinbath",
        "03_ushul_fikih",
    }:
        return "ushul_fiqh"
    if raw in {
        "tafsir", "tafsir_muhaqqiq", "tafsir_ahkam", "tafsir_matsur", "tafsir_ulumul_quran",
        "tajwid_qiraat", "tajwid", "qiraat",
        "05_tafsir_dan_ulumul_quran", "15_tajwid_dan_qiraat",
    }:
        return "tafsir"
    if raw in {
        "tarikh", "tarikh_khulafa", "tarikh_thabaqat", "sirah",
        "thabaqat_rijal", "thabaqat", "rijal",
        "07_tarikh_dan_sirah_nabawiyyah", "19_thabaqat_dan_tarajim_rijal",
    }:
        return "tarikh"
    if raw in {"fiqh", "fatawa", "fatawa_masail", "fatawa_dan_masail", "09_fatawa_dan_masail_fiqhiyyah"}:
        return "fiqh"
    if raw in {"fiqh_muqaran", "fiqh_muqaran_muhaqqiq", "fikih-muqaran", "08_fikih_muqaran_dan_umum", "08_fikih_muqaran"}:
        return "fiqh_muqaran"
    if raw in {"fiqh_hanafi", "fiqh_hanafi_muhaqqiq", "fikih-hanafi", "11_fikih_hanafi"}:
        return "fiqh_hanafi"
    if raw in {"fiqh_maliki", "fiqh_maliki_muhaqqiq", "fikih-maliki", "12_fikih_maliki"}:
        return "fiqh_maliki"
    if raw in {"fiqh_hanbali", "fiqh_hanbali_muhaqqiq", "fiqh_hambali", "fikih-hanbali", "13_fikih_hanbali"}:
        return "fiqh_hanbali"
    if raw in {
        "tasawwuf", "tasawwuf_ihya", "tasawwuf_adab", "tasawwuf_adzkar",
        "imam_ghazali", "14_tasawwuf_dan_adzkar",
    }:
        return "tasawwuf"
    if raw in {"aqidah", "aqidah_kalam", "aqidah_ushuluddin", "ushuluddin", "18_aqidah_dan_ushuluddin"}:
        return "aqidah"
    if raw in {"bibliografi_faharis", "bibliografi", "faharis", "26_bibliografi_dan_faharis"}:
        return "bibliografi_faharis"
    if raw in {
        "hasyim_asyari",
        "kh_hasyim_asyari",
        "hasyim-asyari",
        "pesantren_hasyim_asyari",
    }:
        return "hasyim_asyari"
    return raw


def resolve_entity_for_agent(agent_id: str | None) -> str | None:
    """Resolves canonical entity code (e.g. '11_FIKIH_HANAFI') for a concrete agentId."""
    key = (agent_id or "").strip().lower()
    if not key or key in VIRTUAL_BUNDLE_IDS:
        return None
    nid = MASTER_NOTEBOOK_IDS.get(key)
    if not nid:
        return None
    return MASTER_ID_TO_ENTITY.get(nid)


PRODUCT_SERVICE_TITLES: dict[str, str] = {
    "all_specialists": "Semua AI (Tanpa Fikih Tahawwulat)",
    "all_disciplines": "Semua AI (Tanpa Fikih Tahawwulat)",
    "semua_ai_non_tahawwulat": "Semua AI (Tanpa Fikih Tahawwulat)",
    "all_ai": "Semua AI (+ Fikih Tahawwulat)",
    "all_access": "Semua AI (+ Fikih Tahawwulat)",
    "fiqh_tahawwulat": "Akses AI Fikih Tahawwulat (5 Spesialis)",
    "fiqh_syafii": "Akses AI Fikih Syafi'i",
    "fiqh_hanafi": "Akses AI Fikih Hanafi",
    "fiqh_maliki": "Akses AI Fikih Maliki",
    "fiqh_hanbali": "Akses AI Fikih Hanbali",
    "fiqh_muqaran": "Akses AI Fikih Muqaran",
    "fiqh": "Akses AI Fatawa & Masail",
    "hadits": "Akses AI Hadits",
    "tafsir": "Akses AI Tafsir & Ulumul Qur'an",
    "ushul_fiqh": "Akses AI Ushul Fikih",
    "qawaid_fiqhiyyah": "Akses AI Qawaid Fiqhiyyah",
    "nahwu": "Akses AI Bahasa & Sastra Arab",
    "aqidah": "Akses AI Aqidah & Ushuluddin",
    "tarikh": "Akses AI Tarikh & Sirah",
    "tasawwuf": "Akses AI Tasawwuf & Adzkar",
    "bibliografi_faharis": "Akses AI Bibliografi & Faharis",
    "hasyim_asyari": "AI K.H. Hasyim Asy'ari",
}


def get_service_title(scope: str | None, kind: str = "payment") -> str:
    sc = normalize_canonical_scope(scope)
    if sc in ALL_SPECIALISTS_SCOPES:
        return (
            "Semua AI (Masa Coba Tanpa Tahawwulat)"
            if kind == "voucher"
            else "Semua AI (Tanpa Fikih Tahawwulat)"
        )
    if sc in ALL_AI_SCOPES:
        return (
            "Semua AI (Masa Coba)"
            if kind == "voucher"
            else "Semua AI (+ Fikih Tahawwulat)"
        )
    if sc in PRODUCT_SERVICE_TITLES:
        return PRODUCT_SERVICE_TITLES[sc]
    return f"Akses {sc.replace('_', ' ').title()}" if sc else "Belum Ada Akses Aktif"


def duration_days_for_plan(plan: str | None) -> int:
    p = (plan or "").strip().lower()
    if p in PLAN_DURATION_DAYS:
        return PLAN_DURATION_DAYS[p]
    if "1y" in p or "year" in p or "12m" in p or "bahits" in p:
        return 365
    if "6m" in p:
        return 180
    return 30


def canonical_plan_name(plan: str | None, starts_at: str | None = None, expires_at: str | None = None, kind: str = "payment") -> str:
    if kind == "vip":
        return "vip_permanent"
    if kind in ("voucher", "trial"):
        return "trial"
    p = (plan or "").strip().lower()
    if p in ("tholib_1m", "tholib_6m", "bahits_1y"):
        return p
    if "1y" in p or "year" in p or "bahits" in p:
        return "bahits_1y"
    if "6m" in p:
        return "tholib_6m"
    if "1m" in p:
        return "tholib_1m"
    st_dt = parse_iso_utc(starts_at)
    exp_dt = parse_iso_utc(expires_at)
    if st_dt and exp_dt:
        days = (exp_dt - st_dt).days
        if days >= 300:
            return "bahits_1y"
        if days >= 150:
            return "tholib_6m"
    return "tholib_1m"


_vip_cache_lock = threading.Lock()
_vip_cache_by_db: dict[str, dict[str, object]] = {}
_VIP_CACHE_TTL_SEC = 60.0
VIP_CACHE_BUST_PATH = os.environ.get(
    "OT_VIP_CACHE_BUST_PATH",
    os.path.join(os.path.dirname(os.path.abspath(__file__)), ".ot_vip_cache_bust"),
)


def invalidate_vip_cache() -> None:
    """Clears in-process VIP cache and touches cross-worker bust marker."""
    with _vip_cache_lock:
        _vip_cache_by_db.clear()
    try:
        with open(VIP_CACHE_BUST_PATH, "w", encoding="utf-8") as f:
            f.write(str(time.time()))
    except OSError:
        pass


def _current_vip_bust_mtime() -> float:
    try:
        return os.path.getmtime(VIP_CACHE_BUST_PATH)
    except OSError:
        return 0.0


def _resolve_db_cache_key(conn: sqlite3.Connection) -> str:
    try:
        row = conn.execute("PRAGMA database_list").fetchone()
        if row and row[2]:
            return str(row[2])
    except Exception:
        pass
    return f"mem_{id(conn)}"


def get_vip_email_set(conn: sqlite3.Connection, use_cache: bool = True) -> set[str]:
    db_key = _resolve_db_cache_key(conn)
    now = time.time()
    bust_mtime = _current_vip_bust_mtime()
    if use_cache and not db_key.startswith("mem_"):
        with _vip_cache_lock:
            entry = _vip_cache_by_db.get(db_key)
            if (
                entry
                and now < float(entry["expires_at"])
                and float(entry["bust_mtime"]) == bust_mtime
            ):
                return set(entry["emails"])  # type: ignore[arg-type]

    vips = set(STATIC_VIP_WHITELIST)
    c = conn.cursor()
    try:
        for r in c.execute("SELECT lower(email) FROM vip_registry WHERE email IS NOT NULL"):
            if r[0]:
                vips.add(r[0].strip().lower())
    except Exception as e:
        logger.warning("Error reading vip_registry: %s", e)

    try:
        for r in c.execute("""
            SELECT lower(email) FROM users
            WHERE email IS NOT NULL AND (
                is_vip = 1
                OR lower(role) IN ('vip', 'admin', 'guru', 'special')
                OR lower(plan) = 'vip_permanent'
            )
        """):
            if r[0]:
                vips.add(r[0].strip().lower())
    except Exception as e:
        logger.warning("Error reading VIP users: %s", e)

    try:
        for r in c.execute("""
            SELECT DISTINCT COALESCE(lower(u.email), lower(ag.user_id))
            FROM access_grants ag
            LEFT JOIN users u ON ag.user_id = u.id
            WHERE upper(ag.kind) = 'VIP_PERMANENT'
        """):
            if r[0] and "@" in r[0]:
                cleaned = r[0].strip().lower()
                if cleaned.startswith("user_"):
                    cleaned = cleaned.removeprefix("user_")
                elif cleaned.startswith("web_"):
                    cleaned = cleaned.removeprefix("web_")
                vips.add(cleaned)
    except Exception as e:
        logger.warning("Error reading VIP_PERMANENT grants: %s", e)

    if os.path.exists(VIP_JSON_PATH):
        try:
            with open(VIP_JSON_PATH, "r", encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, list):
                for e in data:
                    if isinstance(e, str) and "@" in e:
                        vips.add(e.strip().lower())
        except Exception as e:
            logger.warning("Error reading vip_emails.json: %s", e)

    frozen = frozenset(vips)
    if not db_key.startswith("mem_"):
        with _vip_cache_lock:
            _vip_cache_by_db[db_key] = {
                "emails": frozen,
                "expires_at": now + _VIP_CACHE_TTL_SEC,
                "bust_mtime": bust_mtime,
            }
    return set(frozen)


def is_user_vip(conn: sqlite3.Connection, email: str | None = None, uid: str | None = None, use_cache: bool = True) -> bool:
    email_clean = (email or "").strip().lower()
    if email_clean and email_clean in STATIC_VIP_WHITELIST:
        return True
    vips = get_vip_email_set(conn, use_cache=use_cache)
    if email_clean and email_clean in vips:
        return True
    if uid:
        c = conn.cursor()
        row = c.execute(
            "SELECT email, is_vip, role, plan FROM users WHERE id = ?",
            (uid,),
        ).fetchone()
        if row:
            u_email = (row[0] or "").strip().lower()
            if u_email in vips or bool(row[1]) or (row[2] or "").lower() in VIP_ROLES or (row[3] or "").lower() == "vip_permanent":
                return True
        g = c.execute(
            "SELECT 1 FROM access_grants WHERE user_id = ? AND upper(kind) = 'VIP_PERMANENT' LIMIT 1",
            (uid,),
        ).fetchone()
        if g:
            return True
    return False


def get_share_notebooks_for_scope(scope: str, active_only: bool = False) -> list[tuple[str, str]]:
    """Returns deduplicated list of (entity, notebook_id) using verified hus180402 Master IDs ONLY.

    - all_specialists / all_disciplines: ALL 19 active non-fiqh_tahawwulat discipline Master Notebooks.
    - all_ai / all_access / all / trial: ALL 24 active Master Notebooks.
    - Never emits virtual bundle IDs (e.g. 'all_specialists') as a notebook target.
    """
    sc = normalize_canonical_scope(scope)
    raw_items: list[tuple[str, str]] = []
    if sc in MODULE_SHARE_NOTEBOOKS:
        raw_items = list(MODULE_SHARE_NOTEBOOKS[sc])
    elif sc in ("all_ai", "all_access", "all", "trial"):
        for k in MODULE_SHARE_NOTEBOOKS:
            raw_items.extend(MODULE_SHARE_NOTEBOOKS[k])
    elif sc == "all_specialists":
        for k in MODULE_SHARE_NOTEBOOKS:
            if k != "fiqh_tahawwulat":
                raw_items.extend(MODULE_SHARE_NOTEBOOKS[k])

    seen_ids: set[str] = set()
    result: list[tuple[str, str]] = []
    for entity, nid in raw_items:
        if nid and nid not in seen_ids and entity.lower() not in VIRTUAL_BUNDLE_IDS:
            seen_ids.add(nid)
            result.append((entity, nid))
    return result


def resolve_entity_for_notebook_id(
    notebook_id: str,
    fallback_scope: str = "",
    conn: sqlite3.Connection | None = None,
) -> str:
    """Resolves a concrete Google notebook UUID to its real entity name (e.g. 01_FIKIH_SYAFII).

    Prevents bundle scope names like 'all_specialists'/'all_ai' from leaking into
    provisioning_outbox.entity (which would cause outbox_worker to skip revocations).
    """
    nid = (notebook_id or "").strip().lower()
    if nid and conn is not None:
        try:
            row = conn.execute(
                "SELECT entity FROM notebook_catalog WHERE lower(id) = ? LIMIT 1",
                (nid,),
            ).fetchone()
            ent = str(row[0] or "").strip().upper() if row else ""
            if ent and ent.lower() not in VIRTUAL_BUNDLE_IDS:
                return ent
        except Exception:
            pass
    for sc, items in MODULE_SHARE_NOTEBOOKS.items():
        for ent, m_nid in items:
            if (m_nid or "").strip().lower() == nid:
                return ent.upper()
    for sc, legacy_ids in LEGACY_REVOKE_NOTEBOOKS.items():
        for l_nid in legacy_ids:
            if (l_nid or "").strip().lower() == nid:
                if sc in MODULE_SHARE_NOTEBOOKS and MODULE_SHARE_NOTEBOOKS[sc]:
                    return MODULE_SHARE_NOTEBOOKS[sc][0][0].upper()
                return f"LEGACY_{sc.upper()}"
    fb = (fallback_scope or "").strip()
    if fb and fb.lower() not in VIRTUAL_BUNDLE_IDS:
        return fb.upper()
    return f"NOTEBOOK_{nid[:8].upper()}" if nid else "UNKNOWN_NOTEBOOK"


def get_revoke_notebook_ids_for_scope(scope: str) -> set[str]:
    """Returns Master + ALL Legacy Notebook IDs for a canonical scope for reaper cleanup."""
    sc = normalize_canonical_scope(scope)
    nids: set[str] = set()
    if sc in MODULE_SHARE_NOTEBOOKS:
        nids.update(nid for _, nid in MODULE_SHARE_NOTEBOOKS[sc])
        nids.update(LEGACY_REVOKE_NOTEBOOKS.get(sc, []))
    elif sc in ("all_ai", "all_access", "all", "trial"):
        for k in MODULE_SHARE_NOTEBOOKS:
            nids.update(nid for _, nid in MODULE_SHARE_NOTEBOOKS[k])
            nids.update(LEGACY_REVOKE_NOTEBOOKS.get(k, []))
    elif sc == "all_specialists":
        for k in MODULE_SHARE_NOTEBOOKS:
            if k != "fiqh_tahawwulat":
                nids.update(nid for _, nid in MODULE_SHARE_NOTEBOOKS[k])
                nids.update(LEGACY_REVOKE_NOTEBOOKS.get(k, []))
    return nids


def escape_tg(value: object) -> str:
    """Escapes untrusted text for Telegram parse_mode='HTML' messages."""
    return html.escape(str(value if value is not None else ""), quote=True)


def _redact_tg_token(err_text: str) -> str:
    return re.sub(r"bot\d{6,}:[A-Za-z0-9_-]{20,}", "bot[REDACTED]", err_text)


def _send_telegram_single(token: str, chat_id: str, text: str, max_attempts: int = 4) -> tuple[bool, int | None, str]:
    """Send one Telegram message with retries, Connection: close, HTML fallback, and message_id receipt."""
    url = f"https://api.telegram.org/bot{token}/sendMessage"
    backoffs = (1.2, 2.8, 5.5)
    parse_mode: str | None = "HTML"
    last_err = "unknown_error"

    for attempt in range(1, max_attempts + 1):
        payload: dict[str, object] = {
            "chat_id": chat_id,
            "text": text[:4000],
            "disable_web_page_preview": True,
        }
        if parse_mode:
            payload["parse_mode"] = parse_mode

        req = urllib.request.Request(
            url,
            data=json.dumps(payload).encode("utf-8"),
            headers={
                "Content-Type": "application/json; charset=utf-8",
                "Connection": "close",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=12) as resp:
                raw = resp.read().decode("utf-8", "ignore")
            parsed = json.loads(raw) if raw else {}
            if parsed.get("ok"):
                msg_id = (parsed.get("result") or {}).get("message_id")
                return True, msg_id, ""
            last_err = f"telegram_not_ok:{str(parsed)[:200]}"
        except urllib.error.HTTPError as http_err:
            err_body = ""
            try:
                err_body = http_err.read().decode("utf-8", "ignore")[:300]
            except Exception:
                pass
            last_err = _redact_tg_token(f"HTTP {http_err.code}: {err_body or http_err.reason}")
            if http_err.code == 400 and parse_mode == "HTML" and "parse" in err_body.lower():
                parse_mode = None
                continue
            if http_err.code in (401, 403, 404):
                break
        except Exception as err:
            last_err = _redact_tg_token(f"{type(err).__name__}: {err}")

        if attempt < max_attempts:
            delay = backoffs[min(attempt - 1, len(backoffs) - 1)]
            logger.warning(
                "Telegram send retry %d/%d for chat_id=%s after error: %s (sleep %.1fs)",
                attempt,
                max_attempts,
                chat_id,
                last_err,
                delay,
            )
            time.sleep(delay)

    return False, None, last_err


def _enqueue_failed_telegram(chat_id: str, text: str, last_err: str) -> None:
    record = {
        "chat_id": chat_id,
        "text": text[:4000],
        "last_error": last_err[:300],
        "queued_at_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "retries": 0,
    }
    try:
        os.makedirs(os.path.dirname(TELEGRAM_RETRY_QUEUE_PATH), exist_ok=True)
        with open(TELEGRAM_RETRY_QUEUE_PATH, "a+", encoding="utf-8") as f:
            fcntl.flock(f.fileno(), fcntl.LOCK_EX)
            try:
                f.write(json.dumps(record, ensure_ascii=False) + "\n")
                f.flush()
            finally:
                fcntl.flock(f.fileno(), fcntl.LOCK_UN)
        logger.warning("Queued undelivered Telegram alert for chat_id=%s to %s", chat_id, TELEGRAM_RETRY_QUEUE_PATH)
    except Exception as q_err:
        logger.error("Failed writing Telegram retry queue: %s", q_err)


def flush_pending_telegram_notifications(max_items: int = 15) -> int:
    """Flush any queued Telegram alerts that failed during transient network outages."""
    if not os.path.exists(TELEGRAM_RETRY_QUEUE_PATH):
        return 0
    cfg = load_env_file(OWNER_BOT_ENV_PATH)
    token = cfg.get("TELEGRAM_BOT_TOKEN", "")
    if not token:
        return 0

    delivered = 0
    try:
        with open(TELEGRAM_RETRY_QUEUE_PATH, "r+", encoding="utf-8") as f:
            fcntl.flock(f.fileno(), fcntl.LOCK_EX)
            try:
                lines = [ln.strip() for ln in f.readlines() if ln.strip()]
                if not lines:
                    return 0
                remaining: list[str] = []
                for idx, ln in enumerate(lines):
                    if idx >= max_items:
                        remaining.append(ln)
                        continue
                    try:
                        item = json.loads(ln)
                    except Exception:
                        continue
                    cid = str(item.get("chat_id") or "").strip()
                    txt = str(item.get("text") or "")
                    if not cid or not txt:
                        continue
                    ok, msg_id, err = _send_telegram_single(token, cid, txt, max_attempts=2)
                    if ok:
                        delivered += 1
                        logger.info(
                            "Flushed queued Telegram notification to chat_id=%s message_id=%s",
                            cid,
                            msg_id,
                        )
                    else:
                        retries = int(item.get("retries") or 0) + 1
                        if retries < 40:
                            item["retries"] = retries
                            item["last_error"] = err[:300]
                            remaining.append(json.dumps(item, ensure_ascii=False))
                f.seek(0)
                f.truncate(0)
                if remaining:
                    f.write("\n".join(remaining) + "\n")
                f.flush()
            finally:
                fcntl.flock(f.fileno(), fcntl.LOCK_UN)
    except Exception as exc:
        logger.error("Error flushing Telegram retry queue: %s", exc)
    return delivered


def notify_owner_telegram(text: str) -> bool:
    """Send realtime HTML alert to Owner Telegram (@openturath_bot -> Rafli) with retries + durable queue."""
    cfg = load_env_file(OWNER_BOT_ENV_PATH)
    token = cfg.get("TELEGRAM_BOT_TOKEN", "")
    owner_ids = [x.strip() for x in cfg.get("OWNER_TELEGRAM_IDS", "2015667548").split(",") if x.strip()]
    if not token:
        logger.warning("TELEGRAM_BOT_TOKEN not configured; skipping Telegram alert")
        return False
    first_line = re.sub(r"<[^>]+>", "", (text or "").splitlines()[0])[:90].strip() if text else ""
    ok_any = False
    for oid in owner_ids:
        ok, msg_id, last_err = _send_telegram_single(token, oid, text, max_attempts=4)
        if ok:
            ok_any = True
            logger.info(
                "Telegram notification delivered to chat_id=%s message_id=%s header=%r",
                oid,
                msg_id,
                first_line,
            )
        else:
            logger.error("Failed sending Telegram notification to %s after 4 attempts: %s", oid, last_err)
            _enqueue_failed_telegram(oid, text, last_err)
    return ok_any

FREE_PUBLIC_NOTEBOOKS: dict[str, str] = {
    "habib_umar": "3e4e3e92-a31b-49c9-b9a5-4c7217d86a6e",
    "syaikh_al_buthi": "502f3cc9-2d61-40d5-b296-85501d2a978e",
    "syaikh_syarawi": "6b2e1192-c5ec-4b2a-83f8-c4693b6188e3",
    "dr_yousry_gabr": "2589362e-12db-41d6-9db2-a0066cdf1ad5",
    "prof_ali_gomaa": "3abdf3a8-b66d-41fb-ba57-664e615525d3",
    "prof_ahmad_mabad": "345d6b26-9bb8-4d6e-acb9-3c65d2669d8e",
    "syaikh_awwamah": "7d18211c-1c63-435e-8883-db16322f415e",
}

# =============================================================================
# 4. PRIVATE CODE-GATED SCHOLARS (ISOLATED FROM ALL_AI, ALL_SPECIALISTS & TRIAL)
# =============================================================================
PRIVATE_PUBLIC_NOTEBOOKS: dict[str, dict[str, object]] = {
    "hasyim_asyari": {
        "id": "hasyim_asyari",
        "notebook_id": "449141e2-a66f-4251-a350-e4904ef0d63d",
        "entity": "PESANTREN_HASYIM_ASYARI",
        "scope": "hasyim_asyari",
        "is_public_link": True,
        "title": "K.H. Hasyim Asy'ari",
        "titleArabic": "الشيخ محمد هاشم أشعري",
        "subtitleAcademic": "Hadratussyaikh · Khazanah Pesantren",
        "description": "Telusuri pemikiran, fatwa, risalah, dan karya-karya Hadratussyaikh K.H. Hasyim Asy'ari.",
        "arabicCalligraphy": "هاشم أشعري",
        "focusTagId": "Khazanah Nusantara",
        "focusTagEn": "Archipelago Turath",
        "focusTagAr": "التراث الإندونيسي",
        "badgeLabel": "EKSKLUSIF",
        "portraitAsset": "assets/images/scholars/hasyim_asyari.png",
        "suggestedPrompts": [
            "Apa pokok pemikiran K.H. Hasyim Asy'ari dalam Adabul 'Alim wal Muta'allim?",
            "Bagaimana fatwa dan pandangan K.H. Hasyim Asy'ari tentang persatuan umat?",
            "Jelaskan isi utama Risalah Ahlussunnah wal Jama'ah karya K.H. Hasyim Asy'ari.",
        ],
    },
}

PRIVATE_EXCLUSIVE_SCOPES: frozenset[str] = frozenset(PRIVATE_PUBLIC_NOTEBOOKS.keys())

# =============================================================================
# 5. REFERRAL V1 CONSTANTS & SINGLE-FORMULA REWARD CALCULATOR
# =============================================================================
REFERRAL_CODE_PREFIX = "OTR-"
REFERRAL_MAX_ROLLING_365D = 12
REFERRAL_HOLD_DAYS = 7
REFERRAL_CREDIT_EXPIRY_DAYS = 365
REFERRAL_MIN_AMOUNT_IDR = 49000
REFERRAL_INSTALL_BONUS_DAYS = 3
REFERRAL_INSTALL_MAX_365D = 20

REFERRAL_REFEREE_BONUS_DAYS: dict[str, int] = {
    "tholib_1m": 7,
    "tholib_6m": 14,
    "bahits_1y": 30,
}

RESERVED_REFERRAL_WORDS: frozenset[str] = frozenset({
    "OPENTURATH",
    "ADMIN",
    "RESMI",
    "OFFICIAL",
    "OWNER",
    "STAFF",
    "SUPPORT",
    "GRATIS",
    "FREE",
    "PROMO",
    "DISKON",
    "TEST",
    "TESTING",
    "TURATH",
    "KHHA",
    "KHHA83",
    "SAHABAT",
    "VOUCHER",
    "SISTEM",
    "VIP",
    "MURSYID",
    "TAHAWWULAT",
})


def daily_price_idr_for_scope(scope: str | None) -> float:
    """Returns baseline daily IDR rate from canonical SERVER_PRICING tholib_1m / 30."""
    sc = normalize_canonical_scope(scope)
    if sc in SERVER_PRICING and "tholib_1m" in SERVER_PRICING[sc]:
        return float(SERVER_PRICING[sc]["tholib_1m"]["amount"]) / 30.0
    return float(_SPECIALIST_DEFAULT_PLANS["tholib_1m"]["amount"]) / 30.0


def referee_bonus_days_for_plan(plan: str | None) -> int:
    """Maps canonical checkout plan (tholib_1m / tholib_6m / bahits_1y) to referee bonus days."""
    p = (plan or "").strip().lower()
    if p in REFERRAL_REFEREE_BONUS_DAYS:
        return REFERRAL_REFEREE_BONUS_DAYS[p]
    days = duration_days_for_plan(p)
    if days >= 365:
        return 30
    if days >= 180:
        return 14
    if days >= 30:
        return 7
    return 0


def compute_referral_rewards(
    *,
    referee_plan: str,
    referee_amount_idr: int,
    referrer_scope: str | None = None,
) -> dict[str, int]:
    """Single 25% formula across all tiers including all_ai, all_specialists, and single modules."""
    referee_bonus = referee_bonus_days_for_plan(referee_plan)
    if referee_bonus <= 0 or referee_amount_idr < REFERRAL_MIN_AMOUNT_IDR:
        return {
            "referee_bonus_days": 0,
            "referrer_bonus_days": 0,
            "referrer_credit_idr": 0,
        }
    reward_budget_idr = int(math.floor(0.25 * float(referee_amount_idr)))
    if referrer_scope:
        daily = daily_price_idr_for_scope(referrer_scope)
        raw_days = int(math.floor(float(reward_budget_idr) / max(1.0, daily)))
        referrer_days = max(1, min(referee_bonus, raw_days))
        return {
            "referee_bonus_days": referee_bonus,
            "referrer_bonus_days": referrer_days,
            "referrer_credit_idr": 0,
        }
    return {
        "referee_bonus_days": referee_bonus,
        "referrer_bonus_days": 0,
        "referrer_credit_idr": reward_budget_idr,
    }
