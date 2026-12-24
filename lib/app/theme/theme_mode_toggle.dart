import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tawrid_app/shared/ui/app_segmented_toggle.dart';

import 'theme_mode_provider.dart';

// مبدّل المظهر — ثلاثة مقاطع: يتبع النظام، أو يُثبَّت فاتحاً، أو داكناً.
//
// هنا لا في `shared/ui/`: المكوّن البصري (`AppSegmentedToggle`) من المكتبة،
// وهذا وصلُه بالمزوّد. والدرج يبقى «أخرس» لا يعرف Riverpod — القشرة هي من
// تمرّره إليه.
//
// بلا أيقونات: الشمس والقمر ليستا في مجموعة Figma، وثلاثُ كلماتٍ قصيرة
// أوضح من رمزين وثالثٍ لا رمزَ له («النظام»).
class ThemeModeToggle extends ConsumerWidget {
  const ThemeModeToggle({super.key});

  // ترتيب المقاطع — الفهرس في المبدّل يقابل العنصر نفسه هنا.
  static const _modes = [ThemeMode.system, ThemeMode.light, ThemeMode.dark];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);

    return AppSegmentedToggle(
      items: const [
        SegmentItem(label: 'النظام'),
        SegmentItem(label: 'فاتح'),
        SegmentItem(label: 'داكن'),
      ],
      selected: _modes.indexOf(mode),
      onChanged: (i) =>
          ref.read(themeModeProvider.notifier).setMode(_modes[i]),
    );
  }
}
