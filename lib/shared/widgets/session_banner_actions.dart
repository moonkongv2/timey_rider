import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';

/// Keep recovery actions readable while retaining space for mode navigation.
class SessionBannerActions extends StatelessWidget {
  const SessionBannerActions({super.key, required this.actions});
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => TextButtonTheme(
    data: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.brown900,
        disabledForegroundColor: AppColors.brown500,
        minimumSize: const Size(48, 48),
      ).merge(Theme.of(context).textButtonTheme.style),
    ),
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .4,
      ),
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide =
                constraints.maxWidth >= 600 &&
                MediaQuery.textScalerOf(context).scale(16) < 24;
            return SingleChildScrollView(
              key: const ValueKey('sessionBannerScroll'),
              primary: false,
              child: wide
                  ? Row(
                      children: [
                        for (final action in actions) Expanded(child: action),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: actions,
                    ),
            );
          },
        ),
      ),
    ),
  );
}
