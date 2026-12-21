package com.chaekmeokja.book.domain;

import jakarta.persistence.AttributeConverter;
import jakarta.persistence.Converter;

/** {@code books.status}에 {@link BookStatus#value()}(소문자)를 쓴다 */
@Converter
class BookStatusConverter implements AttributeConverter<BookStatus, String> {

    @Override
    public String convertToDatabaseColumn(BookStatus status) {
        return status == null ? null : status.value();
    }

    @Override
    public BookStatus convertToEntityAttribute(String value) {
        return value == null ? null : BookStatus.fromValue(value);
    }
}
