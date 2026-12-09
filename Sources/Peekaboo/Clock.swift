import Foundation

func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }
func elapsed(_ start: UInt64) -> Double {
    let end = now()
    return end >= start ? Double(end - start) / 1e6 : 0
}
