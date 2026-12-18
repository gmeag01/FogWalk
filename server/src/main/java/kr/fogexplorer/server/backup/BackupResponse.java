package kr.fogexplorer.server.backup;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.UUID;

/** 명세서 7-4 백업 목록 항목. */
record BackupResponse(
    UUID id,
    String createdAt,
    int sizeBytes,
    int formatVersion,
    String platform,
    Summary summary) {

  record Summary(int visitedCells, int passedCells, int pins, int sessions) {}

  static String isoSeconds(Instant t) {
    return t.truncatedTo(ChronoUnit.SECONDS).toString();
  }

  static BackupResponse of(
      UUID id,
      Instant createdAt,
      int sizeBytes,
      int formatVersion,
      String platform,
      int visitedCells,
      int passedCells,
      int pins,
      int sessions) {
    return new BackupResponse(
        id,
        isoSeconds(createdAt),
        sizeBytes,
        formatVersion,
        platform,
        new Summary(visitedCells, passedCells, pins, sessions));
  }
}
