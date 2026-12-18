package kr.fogexplorer.server;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import java.util.concurrent.atomic.AtomicInteger;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

/** 서버 API 테스트 공용: 가입·로그인 도우미와 시간을 옮기는 시계. */
@SpringBootTest
@AutoConfigureMockMvc
@Import(MutableClock.Config.class)
public abstract class ApiTestSupport {

  private static final AtomicInteger SEQ = new AtomicInteger();

  @Autowired protected MockMvc mvc;
  @Autowired protected MutableClock clock;

  /** 테스트마다 겹치지 않는 아이디. 같은 DB와 로그인 잠금 상태를 함께 쓰기 때문이다. */
  protected static String newLoginId() {
    return "user_" + SEQ.incrementAndGet();
  }

  protected ResultActions postJson(String path, String json) throws Exception {
    return mvc.perform(post(path).contentType(MediaType.APPLICATION_JSON).content(json));
  }

  protected static String creds(String loginId, String password) {
    return "{\"loginId\":\"" + loginId + "\",\"password\":\"" + password + "\"}";
  }

  /** 가입하고 로그인한 응답 본문. */
  protected String signupAndLogin(String loginId) throws Exception {
    postJson("/api/auth/signup", creds(loginId, "walk2027!")).andExpect(status().isCreated());
    return postJson("/api/auth/login", creds(loginId, "walk2027!"))
        .andExpect(status().isOk())
        .andReturn()
        .getResponse()
        .getContentAsString();
  }

  protected static String read(String json, String path) {
    return JsonPath.read(json, path).toString();
  }
}
