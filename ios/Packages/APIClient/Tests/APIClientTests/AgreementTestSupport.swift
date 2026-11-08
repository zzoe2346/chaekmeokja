import Foundation

/// JSON 본문에서 불리언 칸 하나를 읽는다. 없거나 불리언이 아니면(숫자 1 포함) nil.
func jsonBool(_ body: Data?, _ key: String) -> Bool? {
    guard let body,
        let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
        let number = object[key] as? NSNumber,
        CFGetTypeID(number) == CFBooleanGetTypeID()
    else {
        return nil
    }
    return number.boolValue
}
