package kr.fogexplorer.server.common;

import java.util.Map;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** 서버 상태 확인용 공통 컨트롤러. */
@RestController
@RequestMapping("/api")
public class HealthController {

    /** 서버 정상 동작 여부를 반환한다. */
    @GetMapping("/health")
    public Map<String, String> health() {
        return Map.of("status", "ok");
    }
}
