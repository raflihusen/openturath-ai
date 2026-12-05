import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openturath_ai/models/field_model.dart';
import 'package:openturath_ai/models/agent_model.dart';
import 'package:openturath_ai/core/app_config.dart';
import 'package:openturath_ai/core/theme.dart';

void main() {
  group('Fikih Specialists & Theme Verification', () {
    test(
        'FieldModel fiqh has 6 specialists (including fatawa_masail) and fiqh_tahawwulat is independent field',
        () {
      final fiqhField = FieldModel.getById('fiqh');
      expect(fiqhField.specialistCount, 6);
      expect(fiqhField.agentIds.length, 6);
      expect(
          fiqhField.agentIds,
          containsAll([
            'fiqh_syafii',
            'fiqh_hanafi',
            'fiqh_maliki',
            'fiqh_hanbali',
            'fiqh_muqaran',
            'fatawa_masail',
          ]));

      final tahawwulatField = FieldModel.getById('fiqh_tahawwulat');
      expect(tahawwulatField.specialistCount, 1);
      expect(tahawwulatField.agentIds, contains('fiqh_tahawwulat'));
    });

    test(
        'AgentModel defaultAgents contains standard fiqh specialists and independent tahawwulat',
        () {
      final fiqhAgents =
          AgentModel.defaultAgents.where((a) => a.fieldId == 'fiqh').toList();
      expect(fiqhAgents.length, 6);
      expect(fiqhAgents.map((a) => a.id), contains('fatawa_masail'));

      final fiqhIds = fiqhAgents.map((a) => a.id).toSet();
      expect(
          fiqhIds,
          containsAll([
            'fiqh_syafii',
            'fiqh_hanafi',
            'fiqh_maliki',
            'fiqh_hanbali',
            'fiqh_muqaran',
            'fatawa_masail',
          ]));

      // Check all fiqh specialists have titles
      for (final agent in fiqhAgents) {
        expect(agent.title.isNotEmpty, isTrue);
        expect(agent.titleArabic.isNotEmpty, isTrue);
      }

      // Sovereign Tahawwulat agent check
      final tahawwulatAgent =
          AgentModel.defaultAgents.firstWhere((a) => a.id == 'fiqh_tahawwulat');
      expect(tahawwulatAgent.fieldId, 'fiqh_tahawwulat');
      expect(tahawwulatAgent.price1m, 299000);
      expect(tahawwulatAgent.isActive, isTrue);
    });

    test('AgentModel defaultAgents contains valid active specialists', () {
      final activeAgents =
          AgentModel.defaultAgents.where((a) => a.isActive).toList();
      // 20 AI aktif: 19 disiplin non-Tahawwulat + 1 fiqh_tahawwulat (semua 7 tokoh Khazanah Ulama dinonaktifkan / coming_soon).
      expect(activeAgents.length, equals(20));
      for (final scholarId in const [
        'habib_umar',
        'syaikh_al_buthi',
        'syaikh_syarawi',
        'dr_yousry_gabr',
        'prof_ali_gomaa',
        'prof_ahmad_mabad',
        'syaikh_awwamah',
      ]) {
        expect(activeAgents.map((a) => a.id), isNot(contains(scholarId)));
      }
      expect(activeAgents.map((a) => a.id), contains('qawaid_fiqhiyyah'));
      expect(activeAgents.map((a) => a.id), contains('fatawa_masail'));
      expect(activeAgents.map((a) => a.id), contains('fiqh_tahawwulat'));
      expect(activeAgents.map((a) => a.id), contains('hadits'));
      expect(activeAgents.map((a) => a.id), contains('tasawwuf'));
    });

    test('Default ThemeMode is system for fresh installs', () {
      expect(AppConfig.themeNotifier.value, ThemeMode.system);
    });

    test(
        'AppTheme defines neutral monochrome accent and reading surface tokens',
        () {
      expect(AppTheme.accentDark, const Color(0xFFF5F5F5));
      expect(AppTheme.accentLight, const Color(0xFF171717));
      expect(AppTheme.readingCanvasParchmentLight, const Color(0xFFFAFAFA));
      expect(AppTheme.readingCanvasParchmentDark, const Color(0xFF191919));
    });
  });
}
