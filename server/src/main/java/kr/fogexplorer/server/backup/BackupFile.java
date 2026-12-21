package kr.fogexplorer.server.backup;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;
import java.util.zip.GZIPInputStream;
import java.util.zip.GZIPOutputStream;
import kr.fogexplorer.server.common.ApiException;
import org.springframework.http.HttpStatus;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.node.ArrayNode;
import tools.jackson.databind.node.ObjectNode;

/** 백업 파일 형식 v1(명세서 8장)을 검사하고, 목록용 요약을 세고, 두 백업을 합친다(8-4). */
final class BackupFile {

  static final int FORMAT_VERSION = 1;
  // 압축 폭탄 방지. 칸 한 쌍이 약 23바이트라 20MB면 칸 85만 개까지 받는다.
  // 푼 JSON을 트리로 읽으면 힙을 이 값의 몇 배 쓰므로 크게 올리지 않는다
  static final int MAX_JSON_BYTES = 20 * 1024 * 1024;
  private static final Set<String> PLATFORMS = Set.of("android", "ios");
  private static final Pattern CELL = Pattern.compile("^[0-9a-f]{15}$");

  record Summary(
      int formatVersion,
      String platform,
      String appVersion,
      int visitedCells,
      int passedCells,
      int pins,
      int sessions) {}

  private BackupFile() {}

  static Summary inspect(byte[] gzip, ObjectMapper json) {
    JsonNode root = read(gzip, json);
    if (root == null || !root.isObject()) {
      throw invalid("최상위가 JSON 객체가 아닙니다.");
    }

    JsonNode version = root.get("formatVersion");
    if (version == null || !version.isIntegralNumber() || version.asInt() < 1) {
      throw invalid("formatVersion이 없거나 잘못되었습니다.");
    }
    if (version.asInt() != FORMAT_VERSION) {
      throw new ApiException(
          HttpStatus.UNSUPPORTED_MEDIA_TYPE,
          "UNSUPPORTED_FORMAT_VERSION",
          "서버가 모르는 백업 형식 버전입니다: " + version.asInt());
    }
    requireIntegral(root, "createdAt");
    JsonNode app = root.get("app");
    if (app == null || !app.isObject()) {
      throw invalid("app이 없습니다.");
    }
    String platform = text(app, "platform");
    if (!PLATFORMS.contains(platform)) {
      throw invalid("app.platform은 android 또는 ios여야 합니다.");
    }
    String appVersion = text(app, "version");
    if (appVersion.isEmpty() || appVersion.length() > 20) {
      throw invalid("app.version은 1~20자여야 합니다.");
    }
    text(root, "conquestDbVersion");

    return new Summary(
        FORMAT_VERSION,
        platform,
        appVersion,
        cells(root, "visitedCells"),
        cells(root, "passedCells"),
        items(root, "pins"),
        items(root, "sessions"));
  }

  /**
   * 저장된 최신 백업에 새 업로드를 합친다. 명세서 8-4 규칙 2(칸 합집합, 이른 first_at), 4(핀은 updatedAt이 큰 쪽, 같으면 새
   * 업로드), 5(탐험 기록은 없을 때만 추가). 최상위의 나머지 값은 새 업로드를 따른다. 두 파일 모두 {@link #inspect}를 통과한
   * 것이어야 한다.
   */
  static byte[] merge(byte[] storedGzip, byte[] incomingGzip, ObjectMapper json) {
    JsonNode stored = read(storedGzip, json);
    ObjectNode merged = (ObjectNode) read(incomingGzip, json);
    for (String field : List.of("visitedCells", "passedCells")) {
      Map<String, Long> firstAt = new LinkedHashMap<>();
      for (JsonNode pair : stored.get(field)) {
        firstAt.merge(pair.get(0).asString(), pair.get(1).asLong(), Math::min);
      }
      for (JsonNode pair : merged.get(field)) {
        firstAt.merge(pair.get(0).asString(), pair.get(1).asLong(), Math::min);
      }
      ArrayNode cells = json.createArrayNode();
      firstAt.forEach((cell, at) -> cells.addArray().add(cell).add(at));
      merged.set(field, cells);
    }
    merged.set("pins", mergeById(json, stored.get("pins"), merged.get("pins"), true));
    merged.set("sessions", mergeById(json, stored.get("sessions"), merged.get("sessions"), false));

    ByteArrayOutputStream out = new ByteArrayOutputStream();
    try (GZIPOutputStream gz = new GZIPOutputStream(out)) {
      gz.write(json.writeValueAsBytes(merged));
    } catch (IOException e) {
      throw new UncheckedIOException(e);
    }
    return out.toByteArray();
  }

  private static ArrayNode mergeById(
      ObjectMapper json, JsonNode stored, JsonNode incoming, boolean newerUpdatedAtWins) {
    Map<String, JsonNode> byId = new LinkedHashMap<>();
    for (JsonNode item : stored) {
      byId.put(item.get("id").asString(), item);
    }
    for (JsonNode item : incoming) {
      String id = item.get("id").asString();
      JsonNode old = byId.get(id);
      if (old == null
          || (newerUpdatedAtWins
              && item.path("updatedAt").asLong() >= old.path("updatedAt").asLong())) {
        byId.put(id, item);
      }
    }
    ArrayNode result = json.createArrayNode();
    byId.values().forEach(result::add);
    return result;
  }

  private static JsonNode read(byte[] gzip, ObjectMapper json) {
    try (InputStream in = new GZIPInputStream(new ByteArrayInputStream(gzip))) {
      byte[] raw = in.readNBytes(MAX_JSON_BYTES + 1);
      if (raw.length > MAX_JSON_BYTES) {
        throw BackupService.tooLarge();
      }
      return json.readTree(raw);
    } catch (IOException | JacksonException e) {
      throw invalid("gzip으로 압축한 JSON이 아닙니다.");
    }
  }

  /** {@code [칸 ID 16진수 문자열, first_at]} 쌍의 배열. */
  private static int cells(JsonNode root, String field) {
    JsonNode arr = array(root, field);
    for (JsonNode pair : arr) {
      if (!pair.isArray()
          || pair.size() != 2
          || !pair.get(0).isString()
          || !CELL.matcher(pair.get(0).asString()).matches()
          || !pair.get(1).isIntegralNumber()) {
        throw invalid(field + " 항목은 [\"<15자리 16진수 칸 ID>\", <epoch ms>] 꼴이어야 합니다.");
      }
    }
    return arr.size();
  }

  /** 핀·탐험 기록은 id가 있는 객체인지만 본다. 나머지는 복원하는 앱이 확인한다. */
  private static int items(JsonNode root, String field) {
    JsonNode arr = array(root, field);
    for (JsonNode item : arr) {
      if (!item.isObject() || item.get("id") == null || !item.get("id").isString()) {
        throw invalid(field + " 항목에 id가 없습니다.");
      }
    }
    return arr.size();
  }

  private static JsonNode array(JsonNode root, String field) {
    JsonNode arr = root.get(field);
    if (arr == null || !arr.isArray()) {
      throw invalid(field + " 배열이 없습니다.");
    }
    return arr;
  }

  private static String text(JsonNode node, String field) {
    JsonNode v = node.get(field);
    if (v == null || !v.isString()) {
      throw invalid(field + " 문자열이 없습니다.");
    }
    return v.asString();
  }

  private static void requireIntegral(JsonNode node, String field) {
    JsonNode v = node.get(field);
    if (v == null || !v.isIntegralNumber()) {
      throw invalid(field + " 정수가 없습니다.");
    }
  }

  private static ApiException invalid(String why) {
    return new ApiException(HttpStatus.BAD_REQUEST, "INVALID_BACKUP", "백업 파일이 올바르지 않습니다. " + why);
  }
}
