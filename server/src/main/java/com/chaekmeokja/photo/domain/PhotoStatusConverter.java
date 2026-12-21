package com.chaekmeokja.photo.domain;

import jakarta.persistence.AttributeConverter;
import jakarta.persistence.Converter;

@Converter
class PhotoStatusConverter implements AttributeConverter<PhotoStatus, String> {

    @Override
    public String convertToDatabaseColumn(PhotoStatus status) {
        return status == null ? null : status.value();
    }

    @Override
    public PhotoStatus convertToEntityAttribute(String value) {
        return value == null ? null : PhotoStatus.fromValue(value);
    }
}
