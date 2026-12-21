package kr.fogexplorer.server.backup;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.List;
import java.util.zip.GZIPInputStream;
import java.util.zip.GZIPOutputStream;
import kr.fogexplorer.server.ApiTestSupport;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.core.io.ClassPathResource;
import org.springframework.test.web.servlet.ResultActions;

class BackupApiTest extends ApiTestSupport {

  @Autowired private BackupRepository backups;

  private String token;
  private String example;

  @BeforeEach
  void login() throws Exception {
    token = "Bearer " + read(signupAndLogin(newLoginId()), "$.accessToken");
    example =
        new ClassPathResource("backup/v1-example.json").getContentAsString(StandardCharsets.UTF_8);
  }

  private static byte[] gzip(String json) throws IOException {
    ByteArrayOutputStream out = new ByteArrayOutputStream();
    try (GZIPOutputStream gz = new GZIPOutputStream(out)) {
      gz.write(json.getBytes(StandardCharsets.UTF_8));
    }
    return out.toByteArray();
  }

  private String latestJson() throws Exception {
    byte[] body =
        mvc.perform(get("/api/backups/latest").header("Authorization", token))
            .andReturn()
            .getResponse()
            .getContentAsByteArray();
    try (GZIPInputStream in = new GZIPInputStream(new ByteArrayInputStream(body))) {
      return new String(in.readAllBytes(), StandardCharsets.UTF_8);
    }
  }

  private ResultActions upload(byte[] body) throws Exception {
    // 같은 초에 올린 백업끼리 순서가 섞이지 않게 시간을 조금씩 옮긴다
    clock.advance(Duration.ofSeconds(1));
    return mvc.perform(
        post("/api/backups")
            .header("Authorization", token)
            .contentType("application/gzip")
            .content(body));
  }

  private String uploadedId(byte[] body) throws Exception {
    return read(upload(body).andReturn().getResponse().getContentAsString(), "$.id");
  }

  @Test
  void uploadStoresSpecExampleAndReturnsSummary() throws Exception {
    byte[] body = gzip(example);
    upload(body)
        .andExpect(status().isCreated())
        .andExpect(jsonPath("$.id").isString())
        .andExpect(jsonPath("$.createdAt").isString())
        .andExpect(jsonPath("$.sizeBytes").value(body.length))
        .andExpect(jsonPath("$.formatVersion").value(1))
        .andExpect(jsonPath("$.platform").value("android"))
        .andExpect(jsonPath("$.summary.visitedCells").value(1))
        .andExpect(jsonPath("$.summary.passedCells").value(1))
        .andExpect(jsonPath("$.summary.pins").value(1))
        .andExpect(jsonPath("$.summary.sessions").value(1));
  }

  @Test
  void downloadReturnsFirstBackupUnchangedAndLaterOnesMerged() throws Exception {
    byte[] first = gzip(example);
    byte[] second = gzip(example.replace("\"0.1.0\"", "\"0.2.0\""));
    String firstId = uploadedId(first);
    String secondId = uploadedId(second);

    mvc.perform(get("/api/backups/latest").header("Authorization", token))
        .andExpect(status().isOk())
        .andExpect(content().contentType("application/gzip"))
        .andExpect(header().string("X-Backup-Id", secondId))
        .andExpect(header().exists("X-Backup-Created-At"));
    assertThat(read(latestJson(), "$.app.version")).isEqualTo("0.2.0");
    mvc.perform(get("/api/backups/" + firstId).header("Authorization", token))
        .andExpect(content().bytes(first));
    mvc.perform(get("/api/backups").header("Authorization", token))
        .andExpect(jsonPath("$.items[0].id").value(secondId))
        .andExpect(jsonPath("$.items[1].id").value(firstId));
  }

  @Test
  void otherUsersBackupIsNotFound() throws Exception {
    String id = uploadedId(gzip(example));
    String other = "Bearer " + read(signupAndLogin(newLoginId()), "$.accessToken");
    mvc.perform(get("/api/backups/" + id).header("Authorization", other))
        .andExpect(status().isNotFound())
        .andExpect(jsonPath("$.code").value("BACKUP_NOT_FOUND"));
    mvc.perform(get("/api/backups/not-a-uuid").header("Authorization", token))
        .andExpect(jsonPath("$.code").value("BACKUP_NOT_FOUND"));
    mvc.perform(get("/api/backups/latest").header("Authorization", other))
        .andExpect(status().isNotFound());
  }

  @Test
  void mergesUploadIntoLatestBackup() throws Exception {
    upload(gzip(example)).andExpect(status().isCreated());
    // 다른 기기: 같은 칸을 더 일찍 열었고, 새 칸 하나, 같은 핀을 나중에 고침, 다른 탐험 기록
    String deviceB =
        example
            .replace(
                "[ [\"8a30e1ca8b47fff\", 1766889120000] ]",
                "[ [\"8a30e1ca8b47fff\", 1766889000000], [\"8a30e1ca8b4ffff\", 1766889500000] ]")
            .replace("1766889455000", "1766889999000")
            .replace("창가 자리", "B 메모")
            .replace("c41d2b7a-8f6e-4a3b-9d2c-1e0f5a6b7c8d", "d52e3c8b-9f7f-4b4c-8e3d-2f1a6b7c8d9e");
    upload(gzip(deviceB))
        .andExpect(status().isCreated())
        .andExpect(jsonPath("$.summary.visitedCells").value(2))
        .andExpect(jsonPath("$.summary.pins").value(1))
        .andExpect(jsonPath("$.summary.sessions").value(2));
    // 예전 기기가 고치기 전 핀을 다시 올려도 나중에 고친 핀이 남는다
    upload(gzip(example)).andExpect(status().isCreated());

    String merged = latestJson();
    List<List<Object>> cells = JsonPath.read(merged, "$.visitedCells");
    assertThat(cells)
        .containsExactly(
            List.of("8a30e1ca8b47fff", 1766889000000L), List.of("8a30e1ca8b4ffff", 1766889500000L));
    assertThat(read(merged, "$.pins[0].memo")).isEqualTo("B 메모");
    assertThat(read(merged, "$.sessions.length()")).isEqualTo("2");
    assertThat(read(merged, "$.passedCells.length()")).isEqualTo("1");
  }

  @Test
  void keepsOnlyFiveNewestBackups() throws Exception {
    String oldest = uploadedId(gzip(example));
    for (int i = 0; i < 5; i++) {
      upload(gzip(example)).andExpect(status().isCreated());
    }
    String list =
        mvc.perform(get("/api/backups").header("Authorization", token))
            .andExpect(jsonPath("$.items.length()").value(5))
            .andReturn()
            .getResponse()
            .getContentAsString();
    assertThat(list).doesNotContain(oldest);
  }

  @Test
  void rejectsBrokenFiles() throws Exception {
    upload("not gzip".getBytes())
        .andExpect(status().isBadRequest())
        .andExpect(jsonPath("$.code").value("INVALID_BACKUP"));
    upload(gzip("[1, 2]")).andExpect(jsonPath("$.code").value("INVALID_BACKUP"));
    // 칸 ID를 숫자로 쓰면 큰 값이 일부 파서에서 바뀌므로 문자열만 받는다(명세서 8-2)
    upload(gzip(example.replace("[\"8a30e1ca8b47fff\", 1766889120000]", "[622236750694711295, 1]")))
        .andExpect(jsonPath("$.code").value("INVALID_BACKUP"));
    upload(gzip(example.replace("\"android\"", "\"windows\"")))
        .andExpect(jsonPath("$.code").value("INVALID_BACKUP"));
    upload(gzip(example.replace("\"pins\": [", "\"pinz\": [")))
        .andExpect(jsonPath("$.code").value("INVALID_BACKUP"));
  }

  @Test
  void rejectsNewerFormatVersion() throws Exception {
    upload(gzip(example.replace("\"formatVersion\": 1", "\"formatVersion\": 2")))
        .andExpect(status().isUnsupportedMediaType())
        .andExpect(jsonPath("$.code").value("UNSUPPORTED_FORMAT_VERSION"));
  }

  @Test
  void rejectsFilesOverTenMegabytes() throws Exception {
    upload(new byte[BackupService.MAX_UPLOAD_BYTES + 1])
        .andExpect(status().isContentTooLarge())
        .andExpect(jsonPath("$.code").value("BACKUP_TOO_LARGE"));
  }

  @Test
  void rejectsFilesThatUnzipTooLarge() throws Exception {
    // 압축하면 수십 KB지만 풀면 상한을 넘는 파일(압축 폭탄)
    String pad = " ".repeat(BackupFile.MAX_JSON_BYTES);
    upload(gzip(example.replace("\"pins\": [", pad + "\"pins\": [")))
        .andExpect(status().isContentTooLarge())
        .andExpect(jsonPath("$.code").value("BACKUP_TOO_LARGE"));
  }

  @Test
  void deleteAllRemovesMyBackupsOnly() throws Exception {
    upload(gzip(example));
    String other = "Bearer " + read(signupAndLogin(newLoginId()), "$.accessToken");
    mvc.perform(
            post("/api/backups")
                .header("Authorization", other)
                .contentType("application/gzip")
                .content(gzip(example)))
        .andExpect(status().isCreated());

    mvc.perform(delete("/api/backups").header("Authorization", token))
        .andExpect(status().isNoContent());
    mvc.perform(get("/api/backups").header("Authorization", token))
        .andExpect(jsonPath("$.items.length()").value(0));
    mvc.perform(get("/api/backups").header("Authorization", other))
        .andExpect(jsonPath("$.items.length()").value(1));
  }

  @Test
  void requiresLogin() throws Exception {
    mvc.perform(get("/api/backups"))
        .andExpect(status().isUnauthorized())
        .andExpect(jsonPath("$.code").value("UNAUTHORIZED"));
  }

  @Test
  void deletingAccountDeletesBackups() throws Exception {
    String id = uploadedId(gzip(example));
    mvc.perform(delete("/api/me").header("Authorization", token)).andExpect(status().isNoContent());
    assertThat(backups.findAllById(List.of(java.util.UUID.fromString(id)))).isEmpty();
  }
}
