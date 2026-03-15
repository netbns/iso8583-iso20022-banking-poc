package com.poc.shared.model;

public record CustomerContext(
        String customerId,
        String merchantId,
        String terminalId,
        String country,
        String currency
) {
}
