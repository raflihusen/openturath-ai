/// Faithful English translations of the canonical legal sections for Maktabah Fikih Tahawwulat.
const legalEnglish = <String, List<(String, String)>>{
  'terms': [
    (
      '1. Operator and scope',
      '''Maktabah Fikih Tahawwulat is operated by Pengelola OpenTurath in Indonesia (“we”). Application users are referred to as “you”. Official support is available at support@openturath.id.

These terms govern account registration, downloading free and paid books, phrase search, syncing bookmarks and reading notes, and device-bound offline reading licenses.'''
    ),
    (
      '2. Agreement and eligibility',
      '''Before signing in or purchasing an exclusive book, you have full access to read these Terms of Service, Privacy Policy, and Payment & Refund Policy.

Self-service accounts and purchases are intended for users aged at least 18 or legally capable of entering into agreements. Institutional representatives must be authorized to act on behalf of their institution.'''
    ),
    (
      '3. Accounts, Email OTP, and Password',
      '''Sign-in uses a 6-digit one-time verification code (OTP) sent to your email address, plus an optional account password configurable in Settings.

Accounts are personal. Never share OTP codes, passwords, or session tokens. If unauthorized access is suspected, revoke your device sessions or reset your password and contact support@openturath.id.'''
    ),
    (
      '4. Nature of the Corpus and Citations',
      '''All texts come from print editions and official digital archives of the Fiqh al-Tahawwulat series. Exact phrase search matches indexed Arabic text inside each book file.

Printed page numbering follows the loaded edition and may vary from other prints. The app is a scholarly library rather than an automated personal fatwa engine; legal rulings require guidance from qualified scholars.'''
    ),
    (
      '5. Free Library, Exclusive Works, and Activation',
      '''Forty-three books in the catalog are permanently free without subscription fees. Exclusive flagship works such as Syarh al-Usus wa al-Munthalaqat require a one-time purchase or official access code redemption.

There is no recurring billing or automatic debit. Pricing and book coverage are clearly displayed prior to Midtrans checkout or code redemption.'''
    ),
    (
      '6. Self-Hosted Infrastructure and Email Delivery',
      '''Authentication, catalog delivery, reading sync, license issuance, and vault search run on our self-hosted backend (maktabah.openturath.id) without requiring third-party consumer accounts to unlock books.

Verification OTP emails are delivered via Resend transactional email, while online purchases are processed securely through Midtrans under their applicable payment terms.'''
    ),
    (
      '7. Permitted Use and Technical Prohibitions',
      '''You receive a non-exclusive license to read books for personal study, classroom reference, and legitimate research.

You may not bulk-extract book streams, attempt to crack .otbook encryption, tamper with license verification or capture protections, or redistribute paid books illegally.'''
    ),
    (
      '8. Intellectual Property and Forensic Editions',
      '''All copyrights in manuscripts, digital edition layouts, search indexes, application source code, and the Maktabah Fikih Tahawwulat name remain owned by the operator and rights holders.

Downloaded paid editions are cryptographically bound to the buyer account and carry a per-buyer invisible forensic identifier.'''
    ),
    (
      '9. Device Quota and Offline Reading License',
      '''Each account may authorize up to 3 active devices concurrently by default (or the account’s assigned quota).

Offline licenses are signed with Ed25519 and bound to your device hardware keychain key (X25519) for a 45-day offline lease, silently refreshed when online.'''
    ),
    (
      '10. Device Revocation and Clock Integrity',
      '''If you switch devices or reach your quota, you may revoke an existing device from Settings -> Devices & Offline Vault.

The offline verifier performs monotonic clock checks; rolling back your system clock may temporarily pause offline access to paid books until clock verification succeeds.'''
    ),
    (
      '11. Reading Progress, Bookmarks, and Notes Sync',
      '''Last-read page, paper settings, bookmarks, notes, and deletion records are stored in account-isolated local storage and synchronized with the server while signed in.

Deletions are tracked via tombstones so removed bookmarks and notes do not reappear on other synced devices.'''
    ),
    (
      '12. Screen Security and Desktop Capabilities',
      '''On Android and iOS, screen capture and recording restrictions are enforced whenever paid exclusive editions are open.

On macOS desktop, window sharing restriction (NSWindow.sharingType) and recorder detection run on a best-effort basis within operating system limits; free books do not enable screen restrictions.'''
    ),
    (
      '13. Application Updates and Package Integrity',
      '''The app checks official updates from maktabah.openturath.id and verifies SHA-256 package digests and bundle signatures before installation.

Support for outdated clients may be discontinued when required to maintain security and cryptographic compatibility.'''
    ),
    (
      '14. Self-Service Account Deletion and Termination',
      '''You may permanently delete your account at any time directly inside Settings -> Delete Account without waiting for manual support tickets.

Account deletion immediately revokes session tokens, removes device bindings, licenses, and reading sync data, while statutory accounting records remain retained per the Privacy Policy.'''
    ),
    (
      '15. Suspension for Security Violations',
      '''The operator may restrict or suspend accounts or licenses involved in unauthorized piracy of paid books, automated server abuse, or access-code fraud.'''
    ),
    (
      '16. Service Availability',
      '''We work to keep maktabah.openturath.id reliable, though scheduled maintenance or upstream outages may cause temporary server downtime.

Already downloaded books remain readable offline throughout your active 45-day license lease.'''
    ),
    (
      '17. Limitation of Liability',
      '''The application is provided on an as-is basis with reasonable editorial and cryptographic care. We are not liable for unsynced local data loss caused by device hardware failure.'''
    ),
    (
      '18. Text and Table of Contents Corrections',
      '''If you spot a typo in indexed text, a misplaced bookmark link, or page offset discrepancy, please report it to support@openturath.id for correction in upcoming book revisions.'''
    ),
    (
      '19. Official Communications',
      '''OTP emails are sent solely when you initiate sign-in. Support will never ask you for your OTP code or account password over WhatsApp or email.'''
    ),
    (
      '20. Changes to Terms',
      '''We may update these terms as features and regulations evolve. The latest version and effective date appear at the top of the document.'''
    ),
    (
      '21. Governing Language',
      '''The Indonesian text serves as the canonical reference; English and Arabic translations are provided for international readability.'''
    ),
    (
      '22. Severability',
      '''If any clause is held unenforceable by a competent court, the remaining provisions continue in full effect.'''
    ),
    (
      '23. Governing Law and Dispute Resolution',
      '''These terms are governed by the laws of the Republic of Indonesia. Disputes should first be addressed amicably through support@openturath.id.'''
    ),
  ],
  'privacy': [
    (
      '1. Scope of this Privacy Policy',
      '''This Privacy Policy explains what data Maktabah Fikih Tahawwulat collects, stores locally and on maktabah.openturath.id, and how you can inspect or erase your account data.'''
    ),
    (
      '2. Identity and Authentication Data',
      '''We process your email address, optional display name, optional password hash, and book ownership status when signing in.

We never request contacts, GPS location, camera, microphone, or broad external storage permissions.'''
    ),
    (
      '3. Device Identifiers and License Keys',
      '''To issue device-bound offline licenses for paid works, the client generates a hashed installation identifier (device_hash), basic platform/model labels, and an X25519 device public key.

Private device keys and session tokens are stored exclusively in OS Keychain/Keystore via FlutterSecureStorage and are never saved in plaintext preferences.'''
    ),
    (
      '4. Reading State and Local Storage Isolation',
      '''Reading position, paper presets, bookmarks, notes, and deletion tombstones are isolated per signed-in account and synced to the server when authenticated.

On Android, automatic cloud backup of sensitive preferences and vaults is disabled.'''
    ),
    (
      '5. Purpose of Processing',
      '''Data is used strictly for authentication, Midtrans payment verification, issuing valid offline licenses, enforcing device quotas, syncing study notes, and protecting exclusive copyrights.'''
    ),
    (
      '6. No Advertising Trackers or Data Sales',
      '''Maktabah Fikih Tahawwulat contains no ad SDKs, performs no cross-app behavioral profiling, and never sells or rents user information.'''
    ),
    (
      '7. Payment Processing (Midtrans)',
      '''During checkout, order ID, amount, and buyer email are transmitted to Midtrans to process QRIS, Virtual Account, or supported payment channels. Card credentials are never stored by us.'''
    ),
    (
      '8. Transactional Email Delivery (Resend)',
      '''Your email address is passed to Resend strictly to deliver one-time verification codes requested by you.'''
    ),
    (
      '9. Transport Security and TLS Pinning',
      '''All API traffic between the client and maktabah.openturath.id or Midtrans uses HTTPS with TLS certificate pinning to block man-in-the-middle interception.'''
    ),
    (
      '10. Retention of Account and Audit Data',
      '''Profile, study sync data, and active device links remain while your account is active. Session tokens expire within 180 days or upon sign-out.

OTP challenges expire rapidly, while licensing audit logs and completed payment ledgers are retained for security auditing and statutory accounting.'''
    ),
    (
      '11. Access, Correction, and Account Deletion',
      '''You can permanently delete your account inside Settings -> Delete Account Permanently, or contact support@openturath.id.

Deleting your account revokes tokens, clears devices, licenses, and reading sync data on both server and device immediately.'''
    ),
    (
      '12. Children’s Privacy',
      '''Self-service registration is not intended for children under 18 without parental/guardian oversight. Contact support@openturath.id to remove any unauthorized minor account data.'''
    ),
    (
      '13. Search Queries',
      '''Exact phrase search across the 43 bundled free books and downloaded works runs locally on your device. Server vault search queries are not used to build long-term user profiles.'''
    ),
    (
      '14. Vault Cache Management',
      '''You can review storage consumption and clear cached offline book files anytime via Settings -> Devices & Offline Vault.'''
    ),
    (
      '15. Security Incident Notification',
      '''In the event of a data security incident affecting your account, impacted tokens will be revoked and mitigation guidance communicated promptly.'''
    ),
    (
      '16. Policy Updates',
      '''Material updates to this policy are reflected with an updated version number inside the application.'''
    ),
    (
      '17. Privacy Contact',
      '''Questions about data processing, deletion requests, or account security may be directed to support@openturath.id.'''
    ),
    (
      '18. Acknowledgment',
      '''By signing in and using account sync or paid licenses, you confirm that you have read and understood this Privacy Policy.'''
    ),
  ],
  'refund': [
    (
      '1. One-Time Purchase Model',
      '''Forty-three books are completely free. Purchases apply only to exclusive flagship works such as Syarh al-Usus wa al-Munthalaqat.'''
    ),
    (
      '2. Payment Methods and Access Codes',
      '''In-app online purchases use Midtrans (QRIS, Virtual Account, and available digital wallets). Official access codes issued through gatherings or WhatsApp can also be redeemed.'''
    ),
    (
      '3. Manual Activation Without Auto-Debit',
      '''Book access is granted permanently for the purchased edition via one-time payment or manual code redemption, without recurring automatic charges.'''
    ),
    (
      '4. Payment vs License Activation',
      '''Successful settlement and offline license download occur sequentially. Once Midtrans confirms payment, ownership is recorded and your device downloads the encrypted edition.'''
    ),
    (
      '5. Delayed Settlement Handling',
      '''If payment has cleared via QRIS/VA and ownership does not update after pressing Check Status, wait 1–2 minutes, refresh your profile, or email support@openturath.id with your invoice number.'''
    ),
    (
      '6. Refund Eligibility',
      '''Because encrypted digital access is fulfilled upon activation, completed purchases are generally final. Full refunds are processed within 7 working days in cases of:
• Duplicate billing on an identical order.
• Persistent server-side activation failure unresolved within 2 working days.
• System pricing errors.'''
    ),
    (
      '7. How to Request a Refund',
      '''Send a request to support@openturath.id with your registered email, Midtrans order/invoice ID, and proof of payment.'''
    ),
    (
      '8. Ineligible Refund Claims',
      '''Repeated claims lacking technical defects, abusive chargebacks, or copyright infringement attempts may be declined.'''
    ),
    (
      '9. Promotional Pricing',
      '''Promotional prices are not applied retroactively to purchases finalized before the promotion began.'''
    ),
    (
      '10. Statutory Consumer Rights',
      '''Nothing in this policy restricts mandatory consumer rights guaranteed under Indonesian law.'''
    ),
    (
      '11. Billing Support Hours',
      '''Transaction support operates Monday – Friday, 09:00 – 17:00 WIB with a maximum initial response target of 2 working days.'''
    ),
  ],
  'guideline': [
    (
      '1. Ethos of Studying Fiqh al-Tahawwulat',
      '''Studying the signs of the end times and civilizational shifts brings steadiness of heart, strengthens faith, and fosters measured wisdom amidst tribulations.'''
    ),
    (
      'Adab 1 · Sincere Intention in Studying Prophetic Methodology',
      '''Read Maktabah Fikih Tahawwulat sincerely to understand the fourth pillar of Islamic educational methodology alongside Islam, Iman, and Ihsan.'''
    ),
    (
      'Adab 2 · Follow Scholarly Progression and Chains',
      '''Begin with foundational primers such as al-Usus wa al-Munthalaqat, al-Iqlid, and an-Nubdzah as-Sughra before delving into longer commentaries and treatises.'''
    ),
    (
      'Adab 3 · Verify Quotes Against Original Pages',
      '''When citing exact search results in teaching or writing, verify them on the full book page and state the book title, author, and printed page faithfully.'''
    ),
    (
      'Adab 4 · Avoid Hasty Real-World Projection',
      '''Fiqh al-Tahawwulat trains restraint against rushing to pin passing headlines onto specific eschatological signs without qualified scholarly authority.'''
    ),
    (
      'Adab 5 · Consult Qualified Teachers',
      '''Digital libraries assist study and review, never replacing live instruction (talaqqi) with reliable scholars.'''
    ),
    (
      'Adab 6 · Respect Authors’ and Publishers’ Trust',
      '''Never pirate, resell screenshots of, or strip encryption from paid editions. Respecting scholarly rights sustains preservation efforts.'''
    ),
    (
      'Adab 7 · Use Exact Phrase Search Carefully',
      '''Search in Maktabah Fikih Tahawwulat uses strict Syamilah-style exact phrase matching without silent synonym expansion. Try shorter phrases or alternate hamza/alif spellings when needed.'''
    ),
    (
      'Adab 8 · Report Corrections Courteously',
      '''Report any OCR typo, broken index link, or page numbering variance politely to support@openturath.id so future book builds improve.'''
    ),
    (
      '10. Limits on Practical Rulings',
      '''Do not rely on isolated excerpts as the sole basis for community rulings without reviewing full chapter context and consulting qualified scholars.'''
    ),
    (
      '11. Integrity When Sharing Notes',
      '''When sharing study notes or citations with students, preserve full sentence context and cite exact titles and printed pages.'''
    ),
  ],
  'contact': [
    (
      '1. Support and Assistance',
      '''Our team assists with OTP/password sign-in, access code redemption, Midtrans payments, device quota revocation, and corpus typo reports.'''
    ),
    (
      '2. Official Channels',
      '''• Support & Transactions: support@openturath.id
• Privacy & Account Deletion Requests: support@openturath.id
• Copyright & Text Corrections: support@openturath.id
• Operator Location: Indonesia
• Operating Hours: Monday – Friday, 09:00 – 17:00 WIB
• Response Target: Within 2 working days'''
    ),
    (
      '3. Account & OTP Safety',
      '''Our team will never request your email OTP code, password, or card details. Communicate exclusively through the official email addresses listed above.'''
    ),
  ],
};
