import Foundation
import UIKit

#if DEBUG
    /// Debug 빌드의 칙칙함 빼기 시험(`DSColorStage`)만 쓴다.
    /// OKLCH 색(밝기 `l` 0~1, 채도 `c`, 색상 `h` 도). 사람 눈에 고르게 밝기·채도를 바꿀 때 쓴다.
    /// 변환식은 Björn Ottosson의 Oklab(https://bottosson.github.io/posts/oklab/).
    struct OKLCH {
        var l: Double
        var c: Double
        var h: Double

        init(l: Double, c: Double, h: Double) {
            self.l = l
            self.c = c
            self.h = h
        }

        /// 이미 해석된 색에서 만든다.
        init(_ color: UIColor) {
            var red: CGFloat = 0
            var green: CGFloat = 0
            var blue: CGFloat = 0
            var alpha: CGFloat = 0
            color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            func linear(_ value: CGFloat) -> Double {
                let channel = Double(value)
                return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
            }
            let (r, g, b) = (linear(red), linear(green), linear(blue))
            let lCone = cbrt(0.412_221_470_8 * r + 0.536_332_536_3 * g + 0.051_445_992_9 * b)
            let mCone = cbrt(0.211_903_498_2 * r + 0.680_699_545_1 * g + 0.107_396_956_6 * b)
            let sCone = cbrt(0.088_302_461_9 * r + 0.281_718_837_6 * g + 0.629_978_700_5 * b)
            let lightness = 0.210_454_255_3 * lCone + 0.793_617_785 * mCone - 0.004_072_046_8 * sCone
            let a = 1.977_998_495_1 * lCone - 2.428_592_205 * mCone + 0.450_593_709_9 * sCone
            let bAxis = 0.025_904_037_1 * lCone + 0.782_771_766_2 * mCone - 0.808_675_766 * sCone
            l = lightness
            c = (a * a + bAxis * bAxis).squareRoot()
            h = atan2(bAxis, a) * 180 / .pi
        }

        /// sRGB 색. 화면에 못 그리는 색이면 색상과 밝기는 두고 채도만 줄인다.
        var uiColor: UIColor {
            if let rgb = Self.rgb(l: l, c: c, h: h) { return Self.make(rgb) }
            var low = 0.0
            var high = c
            for _ in 0..<20 {
                let mid = (low + high) / 2
                if Self.rgb(l: l, c: mid, h: h) != nil { low = mid } else { high = mid }
            }
            return Self.make(Self.rgb(l: l, c: low, h: h) ?? (l, l, l))
        }

        private static func make(_ rgb: (Double, Double, Double)) -> UIColor {
            func encode(_ value: Double) -> CGFloat {
                let clamped = min(max(value, 0), 1)
                return CGFloat(clamped <= 0.003_130_8 ? clamped * 12.92 : 1.055 * pow(clamped, 1 / 2.4) - 0.055)
            }
            return UIColor(red: encode(rgb.0), green: encode(rgb.1), blue: encode(rgb.2), alpha: 1)
        }

        /// 선형 sRGB. 범위를 벗어나면 `nil`.
        private static func rgb(l: Double, c: Double, h: Double) -> (Double, Double, Double)? {
            let radians = h * .pi / 180
            let a = c * cos(radians)
            let b = c * sin(radians)
            let lCone = pow(l + 0.396_337_777_4 * a + 0.215_803_757_3 * b, 3)
            let mCone = pow(l - 0.105_561_345_8 * a - 0.063_854_172_8 * b, 3)
            let sCone = pow(l - 0.089_484_177_5 * a - 1.291_485_548 * b, 3)
            let red = 4.076_741_662_1 * lCone - 3.307_711_591_3 * mCone + 0.230_969_929_2 * sCone
            let green = -1.268_438_004_6 * lCone + 2.609_757_401_1 * mCone - 0.341_319_396_5 * sCone
            let blue = -0.004_196_086_3 * lCone - 0.703_418_614_7 * mCone + 1.707_614_701 * sCone
            let range = -0.000_1...1.000_1
            guard range.contains(red), range.contains(green), range.contains(blue) else { return nil }
            return (red, green, blue)
        }
    }
#endif
