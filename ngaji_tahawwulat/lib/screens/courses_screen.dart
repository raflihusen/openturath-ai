import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/product_pricing.dart';
import '../models/community_and_course_models.dart';
import '../services/community_course_service.dart';
import '../services/maktabah_api_service.dart';
import '../widgets/bookstore_surfaces.dart';
import 'course_workspace_screen.dart';

/// Pilar 3: Daftar Modul Fikih Tahawwulat bergaya Option B (Quiet Architectural Grid).
/// Menampilkan kurikulum terstruktur ala Udemy × Maven dengan nomor indeks Swiss,
/// progres penyelesaian nyata, dan ruang belajar PDF + TOC di dalam aplikasi.
class CoursesScreen extends StatefulWidget {
  const CoursesScreen({super.key});

  @override
  State<CoursesScreen> createState() => _CoursesScreenState();
}

class _CoursesScreenState extends State<CoursesScreen> {
  final CommunityCourseService _service = CommunityCourseService.instance;

  MaktabahSessionUser? _user;
  List<CourseModule> _courses = const [];
  bool _loading = true;
  String? _error;

  bool get _isAuthor => _user?.isAdmin == true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _courses.isEmpty;
      _error = null;
    });
    try {
      final user = await MaktabahApiService.instance.restoreCachedUser();
      final list = await _service.fetchCourses();
      if (!mounted) return;
      setState(() {
        _user = user;
        _courses = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final user = await MaktabahApiService.instance.restoreCachedUser();
      if (!mounted) return;
      setState(() {
        _user = user;
        _loading = false;
        _error = e is MaktabahApiException
            ? e.message
            : 'Belum dapat memuat daftar modul.';
      });
    }
  }

  void _openCourse(CourseModule course) {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => CourseWorkspaceScreen(
              initialCourse: course,
              currentUser: _user,
            ),
          ),
        )
        .then((_) => _load());
  }

  Future<void> _openCreateCourseDialog() async {
    final titleCtrl = TextEditingController();
    final titleArCtrl = TextEditingController();
    final subCtrl = TextEditingController();
    bool isFree = true;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Buat Modul Baru'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Judul Modul',
                    hintText: 'Mis. Pengantar Fikih Tahawwulat',
                  ),
                ),
                const SizedBox(height: OTSpacing.md),
                TextField(
                  controller: titleArCtrl,
                  textDirection: TextDirection.rtl,
                  decoration: const InputDecoration(
                    labelText: 'Judul Arab (opsional)',
                    hintText: 'مبادئ فقه التحولات',
                  ),
                ),
                const SizedBox(height: OTSpacing.md),
                TextField(
                  controller: subCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Ringkasan Singkat',
                  ),
                ),
                const SizedBox(height: OTSpacing.sm),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Akses Gratis untuk Semua'),
                  value: isFree,
                  onChanged: (v) => setDialogState(() => isFree = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                await _service.createCourse(
                  title: titleCtrl.text.trim(),
                  titleAr: titleArCtrl.text.trim(),
                  subtitle: subCtrl.text.trim(),
                  isFree: isFree,
                  orderIndex: _courses.length + 1,
                );
                if (ctx.mounted) Navigator.of(ctx).pop(true);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    titleArCtrl.dispose();
    subCtrl.dispose();
    if (created == true) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    final activeCourses =
        _courses.where((c) => c.completedLessons > 0 && c.completedLessons < c.lessonsCount).toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 860;
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: ListView(
                padding: EdgeInsets.symmetric(
                  horizontal: isWide ? OTSpacing.huge : OTSpacing.lg,
                  vertical: OTSpacing.xl,
                ),
                children: [
                  // ── Header Arsitektural Swiss ──
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        Loc.pick('Modul', 'Modules', 'الوحدات'),
                        style: OTTypography.displayLarge(color: primary),
                      ),
                      const SizedBox(width: OTSpacing.md),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OTSpacing.sm,
                          vertical: OTSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: OTColors.borderSubtle(dark),
                          ),
                          borderRadius: OTRadius.xsBorder,
                        ),
                        child: Text(
                          _courses.length.toString().padLeft(2, '0'),
                          style: OTTypography.captionMedium(color: secondary),
                        ),
                      ),
                      const Spacer(),
                      if (_isAuthor)
                        FilledButton.icon(
                          onPressed: _openCreateCourseDialog,
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Modul'),
                        ),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.md),
                  Divider(height: 1, color: OTColors.borderSubtle(dark)),
                  const SizedBox(height: OTSpacing.xl),

                  ValueListenableBuilder<int>(
                    valueListenable: _service.pendingSyncCountNotifier,
                    builder: (_, pending, __) {
                      if (pending <= 0) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: OTSpacing.lg),
                        child: OfflineCacheBanner(
                          message:
                              '$pending progres modul menunggu sinkronisasi ke server.',
                          onRetry: () async {
                            await _service.flushPendingSync();
                            await _load();
                          },
                        ),
                      );
                    },
                  ),

                  if (_service.lastCoursesFromCache && _courses.isNotEmpty) ...[
                    OfflineCacheBanner(onRetry: _load),
                    const SizedBox(height: OTSpacing.lg),
                  ],

                  if (activeCourses.isNotEmpty) ...[
                    _ContinueCourseBanner(
                      course: activeCourses.first,
                      dark: dark,
                      onOpen: () => _openCourse(activeCourses.first),
                    ),
                    const SizedBox(height: OTSpacing.xl),
                  ],

                  if (_loading)
                    const ArchitecturalSkeletonList(itemCount: 3)
                  else if (_error != null && _courses.isEmpty)
                    QuietStateView.error(
                      title: 'Modul belum termuat',
                      message: _error,
                      onAction: _load,
                    )
                  else if (_courses.isEmpty)
                    QuietStateView.empty(
                      icon: Icons.school_outlined,
                      title: 'Belum ada modul Fikih Tahawwulat',
                      message: _isAuthor
                          ? 'Buat modul pertama Anda beserta bab, materi PDF, dan daftar isinya.'
                          : 'Kurikulum modul Fikih Tahawwulat akan segera tersedia di sini.',
                      actionLabel: _isAuthor ? 'Buat Modul Pertama' : 'Muat Ulang',
                      onAction: _isAuthor ? _openCreateCourseDialog : _load,
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < _courses.length; i++) ...[
                          _CurriculumSpineRow(
                            course: _courses[i],
                            indexNumber: i + 1,
                            isLast: i + 1 == _courses.length,
                            dark: dark,
                            onTap: () => _openCourse(_courses[i]),
                          ),
                        ],
                      ],
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ContinueCourseBanner extends StatelessWidget {
  const _ContinueCourseBanner({
    required this.course,
    required this.dark,
    required this.onOpen,
  });

  final CourseModule course;
  final bool dark;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final pct = (course.progressFraction * 100).round();

    return Container(
      padding: const EdgeInsets.all(OTSpacing.lg),
      decoration: BoxDecoration(
        color: OTColors.surfaceSubtle(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(color: OTColors.borderSubtle(dark)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'LANJUTKAN BELAJAR · $pct%',
                  style: OTTypography.metadataTag(
                    color: OTColors.accent(dark),
                  ),
                ),
                const SizedBox(height: OTSpacing.xs),
                Text(
                  course.title,
                  style: OTTypography.sectionTitle(color: primary),
                ),
                const SizedBox(height: OTSpacing.xs),
                Text(
                  '${course.completedLessons} dari ${course.lessonsCount} materi selesai',
                  style: OTTypography.caption(color: secondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: OTSpacing.md),
          FilledButton(
            onPressed: onOpen,
            child: const Text('Lanjut'),
          ),
        ],
      ),
    );
  }
}

class _CurriculumSpineRow extends StatelessWidget {
  const _CurriculumSpineRow({
    required this.course,
    required this.indexNumber,
    required this.isLast,
    required this.dark,
    required this.onTap,
  });

  final CourseModule course;
  final int indexNumber;
  final bool isLast;
  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final numLabel = indexNumber.toString().padLeft(2, '0');
    final pct = (course.progressFraction * 100).round();
    final isDone = course.lessonsCount > 0 && pct == 100;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 44,
            child: Column(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isDone
                        ? OTColors.marja(dark)
                        : course.completedLessons > 0
                            ? OTColors.accent(dark)
                            : OTColors.surfaceSubtle(dark),
                    borderRadius: OTRadius.xsBorder,
                    border: Border.all(
                      color: isDone
                          ? OTColors.marja(dark)
                          : course.completedLessons > 0
                              ? OTColors.accent(dark)
                              : OTColors.border(dark),
                    ),
                  ),
                  child: Text(
                    numLabel,
                    style: OTTypography.numeric(
                      OTTypography.captionMedium(
                        color: isDone || course.completedLessons > 0
                            ? OTColors.onAccent(dark)
                            : primary,
                      ),
                    ),
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 1,
                      margin: const EdgeInsets.symmetric(vertical: OTSpacing.xs),
                      color: OTColors.borderSubtle(dark),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: OTSpacing.md),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : OTSpacing.lg),
              child: InkWell(
                onTap: onTap,
                borderRadius: OTRadius.cardBorder,
                child: QuietSurfaceCard(
                  padding: const EdgeInsets.all(OTSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'MODUL $numLabel',
                            style: OTTypography.numeric(
                              OTTypography.metadataTag(
                                color: OTColors.accent(dark),
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            course.isFree
                                ? 'Gratis'
                                : course.hasAccess
                                    ? 'Terbuka'
                                    : ProductPricing.formatLocalPrice(
                                        course.priceIdr,
                                      ),
                            style: OTTypography.numeric(
                              OTTypography.captionMedium(color: secondary),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: OTSpacing.sm),
                      if (course.titleAr.isNotEmpty) ...[
                        Directionality(
                          textDirection: TextDirection.rtl,
                          child: Text(
                            course.titleAr,
                            style: OTTypography.arabicQuote(color: primary)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(height: OTSpacing.xs),
                      ],
                      Text(
                        course.title,
                        style: OTTypography.sectionTitle(color: primary),
                      ),
                      if (course.subtitle.isNotEmpty) ...[
                        const SizedBox(height: OTSpacing.xs),
                        Text(
                          course.subtitle,
                          style: OTTypography.body(color: secondary),
                        ),
                      ],
                      const SizedBox(height: OTSpacing.md),
                      Divider(height: 1, color: OTColors.borderSubtle(dark)),
                      const SizedBox(height: OTSpacing.sm),
                      Wrap(
                        spacing: OTSpacing.md,
                        runSpacing: OTSpacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${course.sectionsCount} bab · ${course.lessonsCount} materi',
                            style: OTTypography.numeric(
                              OTTypography.caption(color: secondary),
                            ),
                          ),
                          if (course.lessonsCount > 0)
                            Text(
                              '$pct% selesai',
                              style: OTTypography.numeric(
                                OTTypography.captionMedium(
                                  color: isDone
                                      ? OTColors.marja(dark)
                                      : OTColors.accent(dark),
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (course.lessonsCount > 0) ...[
                        const SizedBox(height: OTSpacing.sm),
                        ClipRRect(
                          borderRadius: OTRadius.xsBorder,
                          child: LinearProgressIndicator(
                            value: course.progressFraction,
                            minHeight: 3,
                            backgroundColor: OTColors.borderSubtle(dark),
                            color: isDone
                                ? OTColors.marja(dark)
                                : OTColors.accent(dark),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
