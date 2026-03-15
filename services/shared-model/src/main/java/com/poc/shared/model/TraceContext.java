package com.poc.shared.model;

public record TraceContext(
        String traceId,
        String spanId
) {
}
