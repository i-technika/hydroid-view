import UIKit

@testable import HydroidView

@MainActor func pendingReach(_ v: UIView) -> Int {
  func count(_ n: HNode) -> Int { (n.hasExcess ? 1 : 0) + n.children.map { count($0) }.reduce(0, +) }
  return (v as? HView).map { count($0.node) } ?? 0
}
