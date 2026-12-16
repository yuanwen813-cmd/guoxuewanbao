import 'package:flutter/material.dart';

import '../../../features/v2/natal_profile_models.dart';
import '../../../features/v2/natal_result_overview_page.dart';
import '../../../features/v2/natal_result_section_page.dart';
import '../../../features/v2/natal_result_sections.dart';
import '../../../features/v2/standalone_destiny_page.dart';

export '../../../features/bazi/bazi_page.dart';
export '../../../features/v2/natal_profiles_page.dart';
export '../../../features/v2/natal_reading_page.dart';

Widget buildNatalResultOverviewPage(Object? extra) {
  return NatalResultOverviewPage(
    profile: extra is BirthProfile ? extra : null,
  );
}

Widget buildNatalResultSectionPage(String sectionType, Object? extra) {
  return NatalResultSectionPage(
    sectionType: NatalResultSectionType.fromRouteValue(sectionType),
    profile: extra is BirthProfile ? extra : null,
  );
}

Widget buildTiebanPage() {
  return const StandaloneDestinyPage(type: StandaloneDestinyType.tieban);
}

Widget buildZiweiPage() {
  return const StandaloneDestinyPage(type: StandaloneDestinyType.ziwei);
}
