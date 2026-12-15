package io.github.yildizib.mirrorline.server

import org.springframework.boot.autoconfigure.SpringBootApplication
import org.springframework.boot.runApplication

@SpringBootApplication(proxyBeanMethods = false)
class MirrorLineServer

fun main(args: Array<String>) {
    runApplication<MirrorLineServer>(*args)
}
