package kr.fogexplorer.server.common;

import java.time.Clock;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/** 토큰 만료와 로그인 잠금을 테스트에서 시간을 옮겨 확인하려고 시계를 빈으로 둔다. */
@Configuration
public class ClockConfig {

  @Bean
  Clock clock() {
    return Clock.systemUTC();
  }
}
