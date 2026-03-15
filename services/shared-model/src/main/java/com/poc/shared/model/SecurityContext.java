package com.poc.shared.model;

public record SecurityContext(
        String tokenizationMethod,
        String panToken,
        String panLast4
) {
}
