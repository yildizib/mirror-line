package io.github.yildizib.mirrorline.server.keys

import io.github.yildizib.mirrorline.server.identity.AuthenticatedPrincipal
import org.springframework.security.core.annotation.AuthenticationPrincipal
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.PathVariable
import org.springframework.web.bind.annotation.PostMapping
import org.springframework.web.bind.annotation.RequestBody
import org.springframework.web.bind.annotation.RestController
import java.util.UUID

@RestController
class KeyLifecycleController(
    private val facade: KeyLifecycleFacade,
) {
    @PostMapping("/v1/key-rotations")
    fun propose(
        @AuthenticationPrincipal actor: AuthenticatedPrincipal,
        @RequestBody request: RotationRequest,
    ): RotationView = facade.propose(actor, request)

    @GetMapping("/v1/key-rotations/{rotationId}")
    fun status(
        @AuthenticationPrincipal actor: AuthenticatedPrincipal,
        @PathVariable rotationId: UUID,
    ): RotationView = facade.status(actor, rotationId)

    @PostMapping("/v1/key-rotations/{rotationId}/acknowledgements")
    fun acknowledge(
        @AuthenticationPrincipal actor: AuthenticatedPrincipal,
        @PathVariable rotationId: UUID,
        @RequestBody request: RotationAcknowledgement,
    ): RotationView = facade.acknowledge(actor, rotationId, request)

    @GetMapping("/v1/keys")
    fun keys(
        @AuthenticationPrincipal actor: AuthenticatedPrincipal,
    ): KeyLifecycleView = facade.keys(actor)

    @GetMapping("/v1/keys/peers/{deviceId}")
    fun peerKeys(
        @AuthenticationPrincipal actor: AuthenticatedPrincipal,
        @PathVariable deviceId: UUID,
    ): KeyLifecycleView = facade.keys(actor, deviceId)
}
