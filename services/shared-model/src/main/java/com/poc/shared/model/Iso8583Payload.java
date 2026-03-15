package com.poc.shared.model;

import java.math.BigDecimal;

public record Iso8583Payload(
        String mti,
        String processingCode,
        String stan,
        String rrn,
        BigDecimal amount,
        String merchantCategoryCode,
        String posEntryMode,
        String tvr,
        String cid,
        String iad
) {
}
