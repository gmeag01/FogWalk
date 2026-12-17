/// 해금 판정에 사용하는 수치 규칙 모음.
class UnlockRules {
  const UnlockRules({
    this.maxAccuracyM = 30,
    this.skipFirstFixes = 2,
    this.jumpSpeedFactor = 3,
    this.jumpAbsSpeedMps = 100,
    this.jumpRebaseCount = 3,
    this.jumpRebaseRadiusM = 50,
    this.walkGapMaxM = 300,
    this.walkGapMaxMs = 60000,
    this.vehicleGapMaxM = 2000,
    this.vehicleGapMaxMs = 120000,
    this.interpStepM = 20,
    this.stillWindowMs = 60000,
    this.stillRadiusM = 30,
    this.stepWindowMs = 30000,
    this.strideMinM = 0.5,
    this.strideMaxM = 1.2,
    this.walkMaxSpeedMps = 2.5,
    this.vehicleWindowMs = 60000,
    this.vehicleSpeedMps = 7,
    this.releaseSteps = 20,
    this.passedMaxSpeedMps = 100,
    this.pendingMs = 60000,
    this.minFixesPerCell = 2,
    this.minPathInCellM = 30,
  });

  final double maxAccuracyM;
  final int skipFirstFixes;
  final double jumpSpeedFactor;
  final double jumpAbsSpeedMps;
  final int jumpRebaseCount;
  final double jumpRebaseRadiusM;
  final double walkGapMaxM;
  final int walkGapMaxMs;
  final double vehicleGapMaxM;
  final int vehicleGapMaxMs;
  final double interpStepM;
  final int stillWindowMs;
  final double stillRadiusM;
  final int stepWindowMs;
  final double strideMinM;
  final double strideMaxM;
  final double walkMaxSpeedMps;
  final int vehicleWindowMs;
  final double vehicleSpeedMps;
  final int releaseSteps;
  final double passedMaxSpeedMps;
  final int pendingMs;
  final int minFixesPerCell;
  final double minPathInCellM;
}
