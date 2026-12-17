package kr.fogexplorer.server;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

/** FogWalk 백엔드 애플리케이션 진입점. */
@SpringBootApplication
public class FogWalkServerApplication {

    public static void main(String[] args) {
        SpringApplication.run(FogWalkServerApplication.class, args);
    }
}
