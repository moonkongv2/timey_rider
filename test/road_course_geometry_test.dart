import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timey_rider/widgets/road_painter.dart';

void main() {
  test('Explicit direction controls the route in a short viewport', () {
    const size = Size(350, 301);
    const duration = Duration(minutes: 5);
    final portrait = createRoadCourseGeometry(
      viewportSize: size,
      duration: duration,
      orientation: Orientation.portrait,
    );
    final landscape = createRoadCourseGeometry(
      viewportSize: size,
      duration: duration,
      orientation: Orientation.landscape,
    );

    expect(portrait.orientation, Orientation.portrait);
    expect(portrait.rowCount, 9);
    expect(portrait.roadBounds.left, 46);
    expect(portrait.roadBounds.top, closeTo(size.height * 0.14, 0.001));
    expect(portrait.roadBounds.bottom, closeTo(size.height * 0.915, 0.001));
    expect(landscape.rowCount, 5);
    expect(landscape.roadBounds, createRoadBounds(size));
    expect(
      landscape,
      createRoadCourseGeometry(viewportSize: size, duration: duration),
    );
  });

  test('Explicit portrait keeps long course rows across viewport heights', () {
    const tallSize = Size(350, 412);
    const shortSize = Size(350, 301);
    RoadCourseGeometry portrait(Size size, int minutes) =>
        createRoadCourseGeometry(
          viewportSize: size,
          duration: Duration(minutes: minutes),
          orientation: Orientation.portrait,
        );

    for (final minutes in [15, 25, 35, 50]) {
      final reference = createRoadCourseGeometry(
        viewportSize: const Size(420, 640),
        duration: Duration(minutes: minutes),
      );
      expect(portrait(tallSize, minutes).rowCount, reference.rowCount);
      expect(portrait(shortSize, minutes).rowCount, reference.rowCount);
    }

    final long = portrait(shortSize, 50);
    final baseline = portrait(shortSize, 5);
    expect(long.canvasSize.height, greaterThan(shortSize.height));
    expect(
      long.roadBounds.height / long.rowCount,
      closeTo(baseline.roadBounds.height / baseline.rowCount, 0.001),
    );
    final startOffset = roadCameraOffsetForGeometryProgress(
      geometry: long,
      progress: 0,
    );
    final finishOffset = roadCameraOffsetForGeometryProgress(
      geometry: long,
      progress: 1,
    );
    expect(startOffset, greaterThan(finishOffset));
    expect(
      startOffset,
      lessThanOrEqualTo(long.canvasSize.height - shortSize.height),
    );
    final finish =
        roadPointForGeometryProgress(long, 1) - Offset(0, finishOffset);
    expect((Offset.zero & shortSize).contains(finish), isTrue);
  });

  test('RoadCourseGeometry keeps five minutes as the current route', () {
    const viewportSize = Size(420, 640);
    final baselinePathLength = createRoadPath(
      viewportSize,
    ).computeMetrics().first.length;
    final geometry = createRoadCourseGeometry(
      viewportSize: viewportSize,
      duration: const Duration(minutes: 5),
    );
    final shortGeometry = createRoadCourseGeometry(
      viewportSize: viewportSize,
      duration: const Duration(minutes: 1),
    );

    expect(geometry.viewportSize, viewportSize);
    expect(geometry.canvasSize.width, viewportSize.width);
    expect(geometry.canvasSize.height, closeTo(viewportSize.height, 0.01));
    expect(geometry.rowCount, 9);
    expect(geometry.roadBounds, createRoadBounds(viewportSize));
    expect(
      roadMetricForGeometry(geometry).length,
      closeTo(baselinePathLength, 0.01),
    );
    expect(shortGeometry.canvasSize.height, closeTo(viewportSize.height, 0.01));
    expect(shortGeometry.rowCount, geometry.rowCount);
  });

  test('RoadCourseGeometry keeps landscape baseline at five rows', () {
    const viewportSize = Size(1200, 520);
    final geometry = createRoadCourseGeometry(
      viewportSize: viewportSize,
      duration: const Duration(minutes: 5),
    );

    expect(geometry.canvasSize.height, closeTo(viewportSize.height, 0.01));
    expect(geometry.rowCount, 5);
    expect(
      roadMetricForGeometry(geometry).length,
      closeTo(createRoadPath(viewportSize).computeMetrics().first.length, 0.01),
    );
  });

  test('RoadCourseGeometry scales long route path metrics by duration', () {
    const viewportSize = Size(420, 640);
    final baselineGeometry = createRoadCourseGeometry(
      viewportSize: viewportSize,
      duration: const Duration(minutes: 5),
    );
    final baselineLength = roadMetricForGeometry(baselineGeometry).length;
    var previousRowCount = baselineGeometry.rowCount;
    var previousCanvasHeight = baselineGeometry.canvasSize.height;

    for (final expectation in const [
      (minutes: 15, factor: 3.0),
      (minutes: 25, factor: 5.0),
      (minutes: 35, factor: 7.0),
      (minutes: 60, factor: 12.0),
    ]) {
      final geometry = createRoadCourseGeometry(
        viewportSize: viewportSize,
        duration: Duration(minutes: expectation.minutes),
      );
      final lengthRatio =
          roadMetricForGeometry(geometry).length / baselineLength;

      expect(geometry.rowCount, greaterThan(previousRowCount));
      expect(geometry.canvasSize.height, greaterThan(previousCanvasHeight));
      expect(lengthRatio, closeTo(expectation.factor, 0.12));
      expect(
        roadStrokeWidthForSize(geometry.viewportSize),
        closeTo(24.36, 0.01),
      );

      previousRowCount = geometry.rowCount;
      previousCanvasHeight = geometry.canvasSize.height;
    }
  });

  test('RoadCourseGeometry camera follows long courses toward the finish', () {
    final geometry = createRoadCourseGeometry(
      viewportSize: const Size(420, 640),
      duration: const Duration(minutes: 60),
    );
    final startOffset = roadCameraOffsetForGeometryProgress(
      geometry: geometry,
      progress: 0,
    );
    final middleOffset = roadCameraOffsetForGeometryProgress(
      geometry: geometry,
      progress: 0.5,
    );
    final finishOffset = roadCameraOffsetForGeometryProgress(
      geometry: geometry,
      progress: 1,
    );

    expect(startOffset, greaterThan(middleOffset));
    expect(middleOffset, greaterThan(finishOffset));
    expect(finishOffset, closeTo(0, 0.01));
    expect(
      startOffset,
      lessThanOrEqualTo(
        geometry.canvasSize.height - geometry.viewportSize.height,
      ),
    );
  });
}
