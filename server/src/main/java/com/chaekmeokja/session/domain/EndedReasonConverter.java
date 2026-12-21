package com.chaekmeokja.session.domain;

import jakarta.persistence.AttributeConverter;
import jakarta.persistence.Converter;

@Converter
class EndedReasonConverter implements AttributeConverter<EndedReason, String> {

    @Override
    public String convertToDatabaseColumn(EndedReason reason) {
        return reason == null ? null : reason.value();
    }

    @Override
    public EndedReason convertToEntityAttribute(String value) {
        return value == null ? null : EndedReason.fromValue(value);
    }
}
