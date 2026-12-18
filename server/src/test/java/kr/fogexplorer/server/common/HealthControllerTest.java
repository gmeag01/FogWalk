package kr.fogexplorer.server.common;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import kr.fogexplorer.server.ApiTestSupport;
import org.junit.jupiter.api.Test;

// 인증 인터셉터가 JPA 저장소를 쓰므로 @WebMvcTest 대신 전체 컨텍스트로 띄운다
class HealthControllerTest extends ApiTestSupport {

  @Test
  void healthReturnsOk() throws Exception {
    mvc.perform(get("/api/health"))
        .andExpect(status().isOk())
        .andExpect(jsonPath("$.status").value("ok"));
  }

  @Test
  void unknownPathUsesErrorShape() throws Exception {
    mvc.perform(get("/api/nope"))
        .andExpect(status().isNotFound())
        .andExpect(jsonPath("$.code").value("NOT_FOUND"));
  }
}
