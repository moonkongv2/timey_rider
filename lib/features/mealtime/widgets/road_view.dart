import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../l10n/app_texts.dart';
import '../models/meal_ingredient.dart';
import '../../../models/vehicle.dart';
import '../models/vehicle_avatar_presentation.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_radius.dart';
import '../../../theme/app_shadows.dart';
import '../../../theme/app_spacing.dart';
import 'goal_star_pulse.dart';
import 'road_painter.dart';
import 'vehicle_widget.dart';

class RoadView extends StatelessWidget {
  const RoadView({
    super.key,
    double? progress,
    double? cameraProgress,
    double? vehicleProgress,
    required this.vehicle,
    this.avatar = VehicleAvatarPresentation.defaultImage,
    this.avatarImageBuilder,
    this.motivationVideoAssetPath,
    this.motivationVideoMilestone,
    this.onMotivationVideoFinished,
    this.showVehicle = true,
    this.showMotivationVideo = true,
    this.ingredients = const [],
    this.ingredientClearProgress,
    this.onCourseMarkerPassed,
    this.isRoadMotionActive = false,
    this.courseDuration = const Duration(minutes: 5),
  }) : cameraProgress = cameraProgress ?? progress ?? 0,
       vehicleProgress = vehicleProgress ?? progress ?? 0,
       progress = vehicleProgress ?? progress ?? 0;

  final double progress;
  final double cameraProgress;
  final double vehicleProgress;
  final VehicleDefinition vehicle;
  final VehicleAvatarPresentation avatar;
  final Widget Function(BuildContext context, String imagePath)?
  avatarImageBuilder;
  final String? motivationVideoAssetPath;
  final int? motivationVideoMilestone;
  final VoidCallback? onMotivationVideoFinished;
  final bool showVehicle;
  final bool showMotivationVideo;
  final List<MealIngredientDefinition> ingredients;
  final double? ingredientClearProgress;
  final ValueChanged<int>? onCourseMarkerPassed;
  final bool isRoadMotionActive;
  final Duration courseDuration;
  static const double _portraitVehicleSize = 164;
  static const double _landscapeVehicleSize = 176;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportSize = Size(constraints.maxWidth, constraints.maxHeight);
        final geometry = createRoadCourseGeometry(
          viewportSize: viewportSize,
          duration: courseDuration,
        );
        final isLandscape = viewportSize.width > viewportSize.height;
        final vehicleSize = math
            .min(
              isLandscape ? _landscapeVehicleSize : _portraitVehicleSize,
              math.min(
                viewportSize.width * (isLandscape ? 0.24 : 0.38),
                viewportSize.height * (isLandscape ? 0.34 : 0.20),
              ),
            )
            .toDouble();
        const videoMargin = 16.0;
        final availableVideoWidth = math.max(
          0.0,
          viewportSize.width - (videoMargin * 2),
        );
        final videoFrameWidth = isLandscape
            ? math
                  .min(viewportSize.width * 0.36, 460.0)
                  .clamp(
                    math.min(320.0, availableVideoWidth),
                    availableVideoWidth,
                  )
                  .toDouble()
            : math.max(0.0, viewportSize.width - (videoMargin * 2));
        final videoFrameHeight = isLandscape
            ? videoFrameWidth * 9 / 16
            : (videoFrameWidth * 0.62).clamp(
                132.0,
                math.max(140.0, viewportSize.height * 0.44),
              );
        final videoFrameLeft = isLandscape
            ? viewportSize.width - videoFrameWidth - videoMargin
            : videoMargin;
        final videoFrameTop = isLandscape
            ? viewportSize.height * 0.18
            : videoMargin;
        final clampedCameraProgress = cameraProgress.clamp(0.0, 1.0).toDouble();
        final clampedVehicleProgress = vehicleProgress
            .clamp(0.0, 1.0)
            .toDouble();
        final cameraOffsetY = roadCameraOffsetForGeometryProgress(
          geometry: geometry,
          progress: clampedCameraProgress,
        );
        final vehiclePlacement = _roadVehiclePlacementForGeometryProgress(
          geometry: geometry,
          progress: clampedVehicleProgress,
          vehicle: vehicle,
          vehicleSize: vehicleSize,
          cameraOffsetY: cameraOffsetY,
          isLandscape: isLandscape,
        );
        final clearProgress =
            (ingredientClearProgress ?? clampedVehicleProgress)
                .clamp(0.0, 1.0)
                .toDouble();
        final visualStyle = RoadCourseVisualStyle.forCourseKind(
          vehicle.courseKind,
        );
        final goalStarSize = isLandscape ? 68.0 : 56.0;

        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: AppRadius.hero,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: visualStyle.backgroundColors,
              stops: visualStyle.backgroundStops,
            ),
            border: Border.all(
              color: AppColors.white.withValues(alpha: 0.72),
              width: 1.2,
            ),
            boxShadow: AppShadows.hero,
          ),
          child: ClipRRect(
            borderRadius: AppRadius.hero,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  top: -cameraOffsetY,
                  width: geometry.canvasSize.width,
                  height: geometry.canvasSize.height,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: _AnimatedRoadPaint(
                          progress: clampedVehicleProgress,
                          isMotionActive: isRoadMotionActive,
                          geometry: geometry,
                          courseKind: vehicle.courseKind,
                        ),
                      ),
                      if (ingredients.isNotEmpty)
                        _RoadIngredientLayer(
                          ingredients: ingredients,
                          clearProgress: clearProgress,
                          geometry: geometry,
                          markerSize: isLandscape ? 50 : 33,
                          goalStarSize: goalStarSize,
                          onCourseMarkerPassed: onCourseMarkerPassed,
                        ),
                      _RoadMarker(
                        position: roadPointForGeometryProgress(geometry, 0),
                        icon: Icons.home_rounded,
                        label: texts.common.start,
                        isActive: true,
                        size: isLandscape ? 42 : 36,
                      ),
                      _GoalStarMarker(
                        position: _goalStarCenterForGeometry(
                          geometry: geometry,
                          size: goalStarSize,
                        ),
                        size: goalStarSize,
                        isPulsing: isRoadMotionActive,
                        semanticLabel: _finishPointSemanticLabel(context),
                      ),
                      if (showVehicle)
                        _PositionedRoadVehicle(
                          progress: clampedVehicleProgress,
                          vehicle: vehicle,
                          vehicleSize: vehicleSize,
                          vehicleLeft: vehiclePlacement.contentOffset.dx,
                          vehicleTop: vehiclePlacement.contentOffset.dy,
                          isVehicleFacingLeft:
                              vehiclePlacement.isVehicleFacingLeft,
                          avatar: avatar,
                          avatarImageBuilder: avatarImageBuilder,
                        ),
                    ],
                  ),
                ),
                if (showMotivationVideo &&
                    motivationVideoAssetPath != null &&
                    motivationVideoMilestone != null)
                  Positioned(
                    left: videoFrameLeft,
                    top: videoFrameTop,
                    width: videoFrameWidth,
                    height: videoFrameHeight.toDouble(),
                    child: _MotivationVideoBubble(
                      key: ValueKey(
                        'motivationVideoBubble_$motivationVideoMilestone',
                      ),
                      assetPath: motivationVideoAssetPath!,
                      onFinished: onMotivationVideoFinished,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

String _finishPointSemanticLabel(BuildContext context) {
  return AppTexts.of(context).common.finishPointSemanticLabel;
}

Offset _goalStarCenterForGeometry({
  required RoadCourseGeometry geometry,
  required double size,
}) {
  final endpoint = roadPointForGeometryProgress(geometry, 1);
  final opticalCenterOffsetY = size * 0.08;
  final margin = size / 2 + 6;

  return Offset(
    endpoint.dx.clamp(margin, geometry.canvasSize.width - margin).toDouble(),
    (endpoint.dy - opticalCenterOffsetY)
        .clamp(margin, geometry.canvasSize.height - margin)
        .toDouble(),
  );
}

class _GoalStarMarker extends StatelessWidget {
  const _GoalStarMarker({
    required this.position,
    required this.size,
    required this.isPulsing,
    required this.semanticLabel,
  });

  final Offset position;
  final double size;
  final bool isPulsing;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: position.dx - (size / 2),
      top: position.dy - (size / 2),
      width: size,
      height: size,
      child: IgnorePointer(
        child: GoalStarPulse(
          size: size,
          isPulsing: isPulsing,
          semanticLabel: semanticLabel,
        ),
      ),
    );
  }
}

class _AnimatedRoadPaint extends StatefulWidget {
  const _AnimatedRoadPaint({
    required this.progress,
    required this.isMotionActive,
    required this.geometry,
    required this.courseKind,
  });

  final double progress;
  final bool isMotionActive;
  final RoadCourseGeometry geometry;
  final VehicleCourseKind courseKind;

  @override
  State<_AnimatedRoadPaint> createState() => _AnimatedRoadPaintState();
}

class _AnimatedRoadPaintState extends State<_AnimatedRoadPaint>
    with TickerProviderStateMixin {
  static const _fieldFootprintAssetPath =
      'assets/mealtime/images/ingredients/footprints.webp';

  late final AnimationController _flowController;
  late final AnimationController _skyPathCloudController;
  ui.Image? _fieldFootprintImage;
  var _fieldFootprintImageLoadId = 0;
  var _isLoadingFieldFootprintImage = false;

  bool get _disableAnimations =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  bool get _shouldAnimate => widget.isMotionActive && !_disableAnimations;

  bool get _shouldAnimateFlow =>
      _shouldAnimate && widget.courseKind != VehicleCourseKind.sky;

  bool get _shouldAnimateSkyPathClouds =>
      _shouldAnimate && widget.courseKind == VehicleCourseKind.sky;

  @override
  void initState() {
    super.initState();
    _flowController = AnimationController(
      vsync: this,
      duration: RoadPainter.flowAnimationDurationForCourseKind(
        widget.courseKind,
      ),
    );
    _skyPathCloudController = AnimationController(
      vsync: this,
      duration: RoadPainter.skyPathCloudAnimationDuration,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveFieldFootprintImage();
    _syncController();
  }

  @override
  void didUpdateWidget(covariant _AnimatedRoadPaint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.courseKind != widget.courseKind) {
      _flowController.duration = RoadPainter.flowAnimationDurationForCourseKind(
        widget.courseKind,
      );
      _resolveFieldFootprintImage();
    }
    if (oldWidget.isMotionActive != widget.isMotionActive ||
        oldWidget.courseKind != widget.courseKind) {
      _syncController();
    }
  }

  void _syncController() {
    if (_shouldAnimateFlow) {
      if (!_flowController.isAnimating) {
        _flowController.repeat();
      }
    } else {
      _flowController.stop();
    }

    if (_shouldAnimateSkyPathClouds) {
      if (!_skyPathCloudController.isAnimating) {
        _skyPathCloudController.repeat();
      }
    } else {
      _skyPathCloudController.stop();
    }
  }

  void _resolveFieldFootprintImage() {
    if (widget.courseKind != VehicleCourseKind.field) {
      _clearFieldFootprintImage();
      return;
    }

    if (_fieldFootprintImage != null || _isLoadingFieldFootprintImage) {
      return;
    }

    _loadFieldFootprintImage();
  }

  Future<void> _loadFieldFootprintImage() async {
    _isLoadingFieldFootprintImage = true;
    final loadId = _fieldFootprintImageLoadId + 1;
    _fieldFootprintImageLoadId = loadId;

    try {
      final data = await rootBundle.load(_fieldFootprintAssetPath);
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      final frame = await codec.getNextFrame();
      codec.dispose();

      if (!mounted ||
          loadId != _fieldFootprintImageLoadId ||
          widget.courseKind != VehicleCourseKind.field) {
        frame.image.dispose();
        return;
      }

      setState(() {
        _fieldFootprintImage?.dispose();
        _fieldFootprintImage = frame.image;
      });
    } catch (_) {
      // Keep the vector footprint fallback if the optional image cannot load.
    } finally {
      if (mounted && loadId == _fieldFootprintImageLoadId) {
        _isLoadingFieldFootprintImage = false;
      }
    }
  }

  void _clearFieldFootprintImage() {
    _fieldFootprintImageLoadId += 1;
    _isLoadingFieldFootprintImage = false;
    _fieldFootprintImage?.dispose();
    _fieldFootprintImage = null;
  }

  @override
  void dispose() {
    _clearFieldFootprintImage();
    _flowController.dispose();
    _skyPathCloudController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_shouldAnimate) {
      return CustomPaint(
        painter: RoadPainter(
          progress: widget.progress,
          geometry: widget.geometry,
          courseKind: widget.courseKind,
          fieldFootprintImage: _fieldFootprintImage,
        ),
      );
    }

    return AnimatedBuilder(
      animation: Listenable.merge([_flowController, _skyPathCloudController]),
      builder: (context, child) {
        return CustomPaint(
          painter: RoadPainter(
            progress: widget.progress,
            laneDashPhase:
                _flowController.value *
                RoadPainter.flowPatternLengthForCourseKind(widget.courseKind),
            skyPathCloudPhase:
                _skyPathCloudController.value * RoadPainter.skyPathCloudGap,
            geometry: widget.geometry,
            courseKind: widget.courseKind,
            fieldFootprintImage: _fieldFootprintImage,
          ),
        );
      },
    );
  }
}

class _RoadIngredientLayer extends StatefulWidget {
  const _RoadIngredientLayer({
    required this.ingredients,
    required this.clearProgress,
    required this.geometry,
    required this.markerSize,
    required this.goalStarSize,
    required this.onCourseMarkerPassed,
  });

  final List<MealIngredientDefinition> ingredients;
  final double clearProgress;
  final RoadCourseGeometry geometry;
  final double markerSize;
  final double goalStarSize;
  final ValueChanged<int>? onCourseMarkerPassed;

  @override
  State<_RoadIngredientLayer> createState() => _RoadIngredientLayerState();
}

class _RoadIngredientLayerState extends State<_RoadIngredientLayer> {
  late double _lastClearProgress;

  @override
  void initState() {
    super.initState();
    _lastClearProgress = widget.clearProgress;
  }

  @override
  void didUpdateWidget(covariant _RoadIngredientLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _reportNewlyPassedMarker();
    _lastClearProgress = widget.clearProgress;
  }

  void _reportNewlyPassedMarker() {
    if (widget.onCourseMarkerPassed == null ||
        widget.clearProgress <= _lastClearProgress ||
        widget.ingredients.isEmpty) {
      return;
    }

    int? highestNewlyPassedIndex;
    for (var index = 0; index < widget.ingredients.length; index += 1) {
      final markerProgress = _ingredientSlotProgress(
        index: index,
        slotCount: widget.ingredients.length,
        geometry: widget.geometry,
        markerSize: widget.markerSize,
        goalStarSize: widget.goalStarSize,
      );
      if (_lastClearProgress < markerProgress &&
          widget.clearProgress >= markerProgress) {
        highestNewlyPassedIndex = index;
      }
    }

    final passedIndex = highestNewlyPassedIndex;
    if (passedIndex != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.onCourseMarkerPassed?.call(passedIndex);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        children: [
          for (var index = 0; index < widget.ingredients.length; index += 1)
            _RoadIngredientMarker(
              key: ValueKey('roadIngredientSlot_$index'),
              ingredient: widget.ingredients[index],
              index: index,
              markerSize: widget.markerSize,
              progress: _ingredientSlotProgress(
                index: index,
                slotCount: widget.ingredients.length,
                geometry: widget.geometry,
                markerSize: widget.markerSize,
                goalStarSize: widget.goalStarSize,
              ),
              clearProgress: widget.clearProgress,
              geometry: widget.geometry,
            ),
        ],
      ),
    );
  }
}

double _ingredientSlotProgress({
  required int index,
  required int slotCount,
  required RoadCourseGeometry geometry,
  required double markerSize,
  required double goalStarSize,
}) {
  final roadLength = roadMetricForGeometry(geometry).length;
  if (roadLength <= 0 || slotCount <= 0) {
    return 0;
  }

  final startReserve = markerSize * 0.8;
  final finishReserve = goalStarSize + (markerSize * 1.6);
  final availableLength = math.max(
    0.0,
    roadLength - startReserve - finishReserve,
  );
  final slotDistance =
      startReserve + (availableLength * (index + 1) / (slotCount + 1));

  return (slotDistance / roadLength).clamp(0.0, 1.0).toDouble();
}

class _RoadIngredientMarker extends StatelessWidget {
  const _RoadIngredientMarker({
    super.key,
    required this.ingredient,
    required this.index,
    required this.markerSize,
    required this.progress,
    required this.clearProgress,
    required this.geometry,
  });

  final MealIngredientDefinition ingredient;
  final int index;
  final double markerSize;
  final double progress;
  final double clearProgress;
  final RoadCourseGeometry geometry;

  @override
  Widget build(BuildContext context) {
    final position = roadPointForGeometryProgress(geometry, progress);
    final isCleared = clearProgress >= progress;

    return Positioned(
      left: position.dx - (markerSize / 2),
      top: position.dy - (markerSize / 2),
      width: markerSize,
      height: markerSize,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 380),
        reverseDuration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutBack,
        switchOutCurve: Curves.easeOutCubic,
        transitionBuilder: (child, animation) {
          return FadeTransition(
            opacity: animation,
            child: ScaleTransition(scale: animation, child: child),
          );
        },
        child: isCleared
            ? SizedBox(key: ValueKey('roadIngredientCleared_$index'))
            : _RoadIngredientChip(
                key: ValueKey('roadIngredientMarker_$index'),
                ingredient: ingredient,
                size: markerSize,
              ),
      ),
    );
  }
}

class _RoadIngredientChip extends StatelessWidget {
  const _RoadIngredientChip({
    super.key,
    required this.ingredient,
    required this.size,
  });

  final MealIngredientDefinition ingredient;
  final double size;

  @override
  Widget build(BuildContext context) {
    final assetPath = ingredient.assetPath;

    return SizedBox.expand(
      child: Center(
        child: assetPath == null
            ? _IngredientEmoji(ingredient: ingredient, size: size)
            : Image.asset(
                assetPath,
                width: size * 0.92,
                height: size * 0.92,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) {
                  return _IngredientEmoji(ingredient: ingredient, size: size);
                },
              ),
      ),
    );
  }
}

class _IngredientEmoji extends StatelessWidget {
  const _IngredientEmoji({required this.ingredient, required this.size});

  final MealIngredientDefinition ingredient;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Text(
      ingredient.emoji,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: size * 0.86, height: 1),
    );
  }
}

class RoadMotivationVideoLayer extends StatelessWidget {
  const RoadMotivationVideoLayer({
    super.key,
    required this.assetPath,
    required this.milestone,
    this.reservedRightInset = 0,
    this.onFinished,
  });

  final String assetPath;
  final int milestone;
  final double reservedRightInset;
  final VoidCallback? onFinished;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, constraints.maxHeight);
          final isLandscape = size.width > size.height;
          const videoMargin = 16.0;
          final availableVideoWidth = math.max(
            0.0,
            size.width - (videoMargin * 2),
          );
          final videoFrameWidth = isLandscape
              ? math
                    .min(size.width * 0.36, 460.0)
                    .clamp(
                      math.min(320.0, availableVideoWidth),
                      availableVideoWidth,
                    )
                    .toDouble()
              : math.max(0.0, size.width - (videoMargin * 2));
          final videoFrameHeight = isLandscape
              ? videoFrameWidth * 9 / 16
              : (videoFrameWidth * 0.62).clamp(
                  132.0,
                  math.max(140.0, size.height * 0.44),
                );
          final videoFrameRightInset = isLandscape
              ? videoMargin + reservedRightInset
              : videoMargin;
          final videoFrameLeft = isLandscape
              ? size.width - videoFrameWidth - videoFrameRightInset
              : videoMargin;
          final videoFrameTop = isLandscape ? size.height * 0.18 : videoMargin;

          return Stack(
            children: [
              Positioned(
                left: videoFrameLeft,
                top: videoFrameTop,
                width: videoFrameWidth,
                height: videoFrameHeight.toDouble(),
                child: _MotivationVideoBubble(
                  key: ValueKey('motivationVideoBubble_$milestone'),
                  assetPath: assetPath,
                  onFinished: onFinished,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class RoadVehicleLayer extends StatelessWidget {
  const RoadVehicleLayer({
    super.key,
    double? progress,
    double? cameraProgress,
    double? vehicleProgress,
    required this.vehicle,
    this.avatar = VehicleAvatarPresentation.defaultImage,
    this.avatarImageBuilder,
    this.courseDuration = const Duration(minutes: 5),
  }) : cameraProgress = cameraProgress ?? progress ?? 0,
       vehicleProgress = vehicleProgress ?? progress ?? 0,
       progress = vehicleProgress ?? progress ?? 0;

  final double progress;
  final double cameraProgress;
  final double vehicleProgress;
  final VehicleDefinition vehicle;
  final VehicleAvatarPresentation avatar;
  final Widget Function(BuildContext context, String imagePath)?
  avatarImageBuilder;
  final Duration courseDuration;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewportSize = Size(
            constraints.maxWidth,
            constraints.maxHeight,
          );
          final geometry = createRoadCourseGeometry(
            viewportSize: viewportSize,
            duration: courseDuration,
          );
          final isLandscape = viewportSize.width > viewportSize.height;
          final vehicleSize = math
              .min(
                isLandscape
                    ? RoadView._landscapeVehicleSize
                    : RoadView._portraitVehicleSize,
                math.min(
                  viewportSize.width * (isLandscape ? 0.24 : 0.38),
                  viewportSize.height * (isLandscape ? 0.34 : 0.20),
                ),
              )
              .toDouble();
          final clampedCameraProgress = cameraProgress
              .clamp(0.0, 1.0)
              .toDouble();
          final clampedVehicleProgress = vehicleProgress
              .clamp(0.0, 1.0)
              .toDouble();
          final cameraOffsetY = roadCameraOffsetForGeometryProgress(
            geometry: geometry,
            progress: clampedCameraProgress,
          );
          final vehiclePlacement = _roadVehiclePlacementForGeometryProgress(
            geometry: geometry,
            progress: clampedVehicleProgress,
            vehicle: vehicle,
            vehicleSize: vehicleSize,
            cameraOffsetY: cameraOffsetY,
            isLandscape: isLandscape,
          );

          return Stack(
            children: [
              _PositionedRoadVehicle(
                progress: clampedVehicleProgress,
                vehicle: vehicle,
                vehicleSize: vehicleSize,
                vehicleLeft: vehiclePlacement.viewportOffset.dx,
                vehicleTop: vehiclePlacement.viewportOffset.dy,
                isVehicleFacingLeft: vehiclePlacement.isVehicleFacingLeft,
                avatar: avatar,
                avatarImageBuilder: avatarImageBuilder,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RoadVehiclePlacement {
  const _RoadVehiclePlacement({
    required this.contentOffset,
    required this.viewportOffset,
    required this.isVehicleFacingLeft,
  });

  final Offset contentOffset;
  final Offset viewportOffset;
  final bool isVehicleFacingLeft;
}

_RoadVehiclePlacement _roadVehiclePlacementForGeometryProgress({
  required RoadCourseGeometry geometry,
  required double progress,
  required VehicleDefinition vehicle,
  required double vehicleSize,
  required double cameraOffsetY,
  required bool isLandscape,
}) {
  final isVehicleFacingLeft = roadIsFacingLeftForGeometryProgress(
    geometry,
    progress,
  );

  final roadPosition = roadPointForGeometryProgress(geometry, progress);
  final anchorOffset = _vehicleRoadAnchorOffset(
    vehicle: vehicle,
    vehicleSize: vehicleSize,
    isLandscape: isLandscape,
    isFacingLeft: isVehicleFacingLeft,
  );

  // Calculate baseline bounded position (as if camera was at vehicle progress)
  final baselineCameraOffsetY = roadCameraOffsetForGeometryProgress(
    geometry: geometry,
    progress: progress,
  );
  final baselineViewportRoadPosition =
      roadPosition - Offset(0, baselineCameraOffsetY);
  final baselineVehiclePosition = baselineViewportRoadPosition + anchorOffset;
  final baselineBoundedOffset = _boundedVehicleOffset(
    size: geometry.viewportSize,
    position: baselineVehiclePosition,
    vehicleSize: vehicleSize,
  );
  final baselineRawOffset = Offset(
    baselineVehiclePosition.dx - (vehicleSize / 2),
    baselineVehiclePosition.dy - (vehicleSize / 2),
  );
  final correction = baselineBoundedOffset - baselineRawOffset;

  // Calculate actual raw position (with current camera)
  final actualViewportRoadPosition = roadPosition - Offset(0, cameraOffsetY);
  final actualVehiclePosition = actualViewportRoadPosition + anchorOffset;
  final actualRawOffset = Offset(
    actualVehiclePosition.dx - (vehicleSize / 2),
    actualVehiclePosition.dy - (vehicleSize / 2),
  );

  final viewportOffset = actualRawOffset + correction;

  return _RoadVehiclePlacement(
    contentOffset: viewportOffset + Offset(0, cameraOffsetY),
    viewportOffset: viewportOffset,
    isVehicleFacingLeft: isVehicleFacingLeft,
  );
}

Offset _vehicleRoadAnchorOffset({
  required VehicleDefinition vehicle,
  required double vehicleSize,
  required bool isLandscape,
  required bool isFacingLeft,
}) {
  final anchorOffset = vehicle.roadAnchorOffset;
  final dxRatio = isLandscape
      ? anchorOffset.landscapeDxRatio
      : anchorOffset.portraitDxRatio;
  final dyRatio = isLandscape
      ? anchorOffset.landscapeDyRatio
      : anchorOffset.portraitDyRatio;
  final facingAdjustedDxRatio = isFacingLeft ? -dxRatio : dxRatio;

  return Offset(vehicleSize * facingAdjustedDxRatio, vehicleSize * dyRatio);
}

Offset _boundedVehicleOffset({
  required Size size,
  required Offset position,
  required double vehicleSize,
}) {
  return Offset(
    _boundedVehicleAxis(
      position.dx - (vehicleSize / 2),
      size.width,
      vehicleSize,
    ),
    _boundedVehicleAxis(
      position.dy - (vehicleSize / 2),
      size.height,
      vehicleSize,
    ),
  );
}

double _boundedVehicleAxis(double value, double extent, double vehicleSize) {
  const margin = 6.0;
  final minValue = math.min(margin, math.max(0.0, extent - vehicleSize));
  final maxValue = extent - vehicleSize - margin;
  if (maxValue < minValue) {
    return (extent - vehicleSize) / 2;
  }
  return value.clamp(minValue, maxValue).toDouble();
}

class _PositionedRoadVehicle extends StatelessWidget {
  const _PositionedRoadVehicle({
    required this.progress,
    required this.vehicle,
    required this.vehicleSize,
    required this.vehicleLeft,
    required this.vehicleTop,
    required this.isVehicleFacingLeft,
    required this.avatar,
    required this.avatarImageBuilder,
  });

  final double progress;
  final VehicleDefinition vehicle;
  final double vehicleSize;
  final double vehicleLeft;
  final double vehicleTop;
  final bool isVehicleFacingLeft;
  final VehicleAvatarPresentation avatar;
  final Widget Function(BuildContext context, String imagePath)?
  avatarImageBuilder;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: vehicleLeft,
      top: vehicleTop,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 260),
        opacity: progress >= 1 ? 0.78 : 1,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeInOutCubic,
          scale: progress >= 1 ? 0.92 : 1,
          child: VehicleWidget(
            vehicle: vehicle,
            size: vehicleSize,
            isFacingLeft: isVehicleFacingLeft,
            isArrived: progress >= 1,
            avatar: avatar,
            avatarImageBuilder: avatarImageBuilder,
          ),
        ),
      ),
    );
  }
}

class _RoadMarker extends StatelessWidget {
  const _RoadMarker({
    required this.position,
    required this.icon,
    required this.isActive,
    required this.size,
    this.label,
  });

  final Offset position;
  final IconData icon;
  final bool isActive;
  final double size;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final markerColor = isActive
        ? AppColors.surfaceYellow.withValues(alpha: 0.92)
        : AppColors.white.withValues(alpha: 0.82);
    final iconColor = isActive ? AppColors.textStrong : AppColors.textPrimary;

    return Positioned(
      left: position.dx - (size / 2),
      top: position.dy - (size / 2),
      width: size,
      height: size,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutBack,
        scale: isActive ? 1 : 0.86,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: markerColor,
            shape: BoxShape.circle,
            border: Border.all(
              color: isActive ? AppColors.primarySoft : AppColors.borderSoft,
              width: 1.4,
            ),
            boxShadow: AppShadows.surface,
          ),
          child: Semantics(
            label: label ?? 'milestone',
            child: Icon(icon, color: iconColor, size: size * 0.56),
          ),
        ),
      ),
    );
  }
}

class _MotivationVideoBubble extends StatefulWidget {
  const _MotivationVideoBubble({
    super.key,
    required this.assetPath,
    this.onFinished,
  });

  final String assetPath;
  final VoidCallback? onFinished;

  @override
  State<_MotivationVideoBubble> createState() => _MotivationVideoBubbleState();
}

class _MotivationVideoBubbleState extends State<_MotivationVideoBubble> {
  static const _initialFallbackDuration = Duration(seconds: 6);

  late final VideoPlayerController _controller;
  Timer? _fallbackTimer;
  Timer? _completionPollTimer;
  bool _isReady = false;
  bool _didFinish = false;

  @override
  void initState() {
    super.initState();
    _fallbackTimer = Timer(_initialFallbackDuration, _finish);
    _controller = VideoPlayerController.asset(
      widget.assetPath,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _controller.addListener(_handleVideoChanged);
    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    try {
      await _controller.initialize();
      await _controller.setLooping(false);
      await _controller.setVolume(0);
      if (_didFinish) {
        return;
      }
      await _controller.play();
      _fallbackTimer?.cancel();
      _fallbackTimer = Timer(
        _controller.value.duration + const Duration(milliseconds: 900),
        _finish,
      );
      _completionPollTimer = Timer.periodic(
        const Duration(milliseconds: 200),
        (_) => _handleVideoChanged(),
      );
      if (mounted) {
        setState(() => _isReady = true);
      }
    } catch (_) {
      // Keep the cue alive until the fallback timer clears it. This avoids
      // immediate state churn if an enabled build is misconfigured.
    }
  }

  void _handleVideoChanged() {
    final value = _controller.value;
    if (_didFinish || !value.isInitialized || value.duration == Duration.zero) {
      return;
    }

    final remaining = value.duration - value.position;
    final isNearEnd = remaining <= const Duration(milliseconds: 250);
    final isStoppedNearEnd =
        !value.isPlaying &&
        value.position > Duration.zero &&
        remaining <= const Duration(milliseconds: 600);

    if (value.isCompleted ||
        value.position >= value.duration ||
        isNearEnd ||
        isStoppedNearEnd) {
      _finish();
    }
  }

  void _finish() {
    if (_didFinish || !mounted) {
      return;
    }
    _didFinish = true;
    _fallbackTimer?.cancel();
    _completionPollTimer?.cancel();
    Future<void>.microtask(() {
      if (mounted) {
        widget.onFinished?.call();
      }
    });
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    _completionPollTimer?.cancel();
    _controller.removeListener(_handleVideoChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isReady) {
      return const SizedBox.shrink();
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: AppRadius.card,
        border: Border.all(color: AppColors.white.withValues(alpha: 0.72)),
        boxShadow: AppShadows.hero,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xs),
        child: ClipRRect(
          borderRadius: AppRadius.compactCard,
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: _controller.value.size.width,
              height: _controller.value.size.height,
              child: VideoPlayer(_controller),
            ),
          ),
        ),
      ),
    );
  }
}
