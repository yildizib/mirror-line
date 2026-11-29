import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/settings/ui/approved_settings_screens.dart';
import 'package:mirrorline/features/settings/ui_service/release_information_controller.dart';
import 'package:mirrorline/shared/widgets/approved_components.dart';

class ReleaseInformationRoute extends ConsumerStatefulWidget {
  const ReleaseInformationRoute({super.key});

  @override
  ConsumerState<ReleaseInformationRoute> createState() =>
      _ReleaseInformationRouteState();
}

class _ReleaseInformationRouteState
    extends ConsumerState<ReleaseInformationRoute> {
  late final ReleaseInformationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = ReleaseInformationController(
      ref.read(releaseInformationFacadeProvider),
    )..load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final state = _controller.status;
      final version = _controller.latestVersion;
      final checking = state == ReleaseInformationStatus.checking;
      final canCheck =
          _controller.installedVersion != null &&
          !checking &&
          !_controller.opening;
      return ApprovedPage(
        title: SettingsDestination.updates.title(context),
        onBack: () => Navigator.of(context).pop(),
        children: [
          if (_controller.installedVersion == null)
            Semantics(
              liveRegion: true,
              child: Text(
                state == ReleaseInformationStatus.loading
                    ? approvedText(
                        context,
                        'Sürüm yükleniyor…',
                        'Loading version…',
                      )
                    : approvedText(
                        context,
                        'Yüklü sürüm bilgisi kullanılamıyor. Güncellemeler kontrol edilemiyor.',
                        'Installed version information is unavailable. Updates cannot be checked.',
                      ),
              ),
            )
          else
            Text(
              approvedText(
                context,
                'Yüklü sürüm: ${_controller.installedVersion}',
                'Installed version: ${_controller.installedVersion}',
              ),
            ),
          const SizedBox(height: 16),
          Text(
            approvedText(
              context,
              'Kontrol yalnızca GitHub’daki resmi herkese açık kararlı sürüm bilgisini kullanır. İndirme veya kurulum yapmaz ve cihaz uyumluluğunu doğrulamaz.',
              'This check uses only official public GitHub stable release information. It does not download or install anything or verify device compatibility.',
            ),
          ),
          const SizedBox(height: 16),
          MergeSemantics(
            child: Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  switch (state) {
                    ReleaseInformationStatus.checking => Text(
                      approvedText(
                        context,
                        'Güncellemeler kontrol ediliyor…',
                        'Checking for updates…',
                      ),
                    ),
                    ReleaseInformationStatus.current => Text(
                      approvedText(
                        context,
                        'Yüklü sürüm, kontrol edilen en son kararlı sürümle aynı.',
                        'The installed version matches the latest checked stable release.',
                      ),
                    ),
                    ReleaseInformationStatus.installedNewer => Text(
                      approvedText(
                        context,
                        'Yüklü sürüm en son kararlı sürümden daha yeni.',
                        'The installed version is newer than the latest stable release.',
                      ),
                    ),
                    ReleaseInformationStatus.available => Text(
                      approvedText(
                        context,
                        'Yeni kararlı sürüm mevcut: $version',
                        'A new stable release is available: $version',
                      ),
                    ),
                    ReleaseInformationStatus.deferred => Text(
                      approvedText(
                        context,
                        '$version sürümünü daha sonra görüntülemeyi seçtin.',
                        'You chose to view release $version later.',
                      ),
                    ),
                    ReleaseInformationStatus.failed => Text(
                      approvedText(
                        context,
                        'Güncellemeler kontrol edilemedi. Yeniden dene.',
                        'Couldn’t check for updates. Try again.',
                      ),
                    ),
                    _ => const SizedBox.shrink(),
                  },
                  if (version != null &&
                      (state == ReleaseInformationStatus.current ||
                          state == ReleaseInformationStatus.installedNewer))
                    Text(
                      approvedText(
                        context,
                        'Kontrol edilen son kararlı sürüm: $version',
                        'Latest checked stable version: $version',
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (state == ReleaseInformationStatus.loading || checking)
            const ApprovedSkeleton(shape: SkeletonShape.form),
          if (state == ReleaseInformationStatus.available) ...[
            if (_controller.openFailed)
              Semantics(
                liveRegion: true,
                child: Text(
                  approvedText(
                    context,
                    'Sürüm sayfası açılamadı. Yeniden dene.',
                    'Couldn’t open the release page. Try again.',
                  ),
                ),
              ),
            ApprovedAction(
              label: approvedText(
                context,
                'Sürüm sayfasını aç',
                'Open release page',
              ),
              busy: _controller.opening,
              onPressed: () => _controller.openRelease(version!),
            ),
            TextButton(
              onPressed: _controller.opening
                  ? null
                  : () => _controller.later(version!),
              child: Text(approvedText(context, 'Daha sonra', 'Later')),
            ),
          ],
          if (_controller.installedVersion != null)
            ApprovedAction(
              label: state == ReleaseInformationStatus.failed
                  ? approvedText(context, 'Yeniden dene', 'Retry')
                  : approvedText(
                      context,
                      'Güncellemeleri kontrol et',
                      'Check for updates',
                    ),
              busy: checking,
              onPressed: canCheck ? _controller.check : null,
            ),
          if (state == ReleaseInformationStatus.unavailable)
            ApprovedAction(
              label: approvedText(context, 'Yeniden dene', 'Retry'),
              onPressed: _controller.load,
            ),
        ],
      );
    },
  );
}
