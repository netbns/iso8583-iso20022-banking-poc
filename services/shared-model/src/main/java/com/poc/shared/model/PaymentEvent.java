package com.poc.shared.model;

import java.time.Instant;

public record PaymentEvent(
        String eventVersion,
        String eventId,
        String transactionId,
        ChannelType channel,
        OperationType operationType,
        Instant occurredAt,
        String producerService,
        String correlationId,
        String idempotencyKey,
        CustomerContext customerContext,
        SecurityContext securityContext,
        TraceContext traceContext,
        Iso8583Payload iso8583Payload,
        Iso20022Payload iso20022Payload
) {
}
