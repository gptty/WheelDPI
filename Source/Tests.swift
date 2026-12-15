import Foundation

@main enum Tests {
    static func main() {
        precondition(packet(0,0,0x2201,4) == [17,255,0,4,34,1] + Array(repeating:0,count:14))
        precondition(packet(9,0x30,1600,7) == [17,255,9,55,0,6,64] + Array(repeating:0,count:13))
        precondition(supported([1,144,224,100,6,64,0,0]) == Array(stride(from:400,through:1600,by:100)))
        precondition(supported([3,32,6,64,0,0]) == [800,1600])
        precondition(supported([3,32,224,0,6,64]).isEmpty)
        var cycle = Cycle(a:800,b:1600,current:1000)
        let reports: [[UInt8]] = [[2,0,0,4,5,6,0,0],[2,0,0,0,0,0,1,0],
                                  [2,0,0,0,0,0,255,0],[0,0,0,0,0,253,0]]
        for report in reports { cycle.wheel(report.withUnsafeBufferPointer(wheelDelta)) }
        var writes = [Int]()
        while let target = cycle.next() {
            cycle.current = target
            writes.append(target)
        }
        precondition(writes == [800,1600,800,1600,800])
        cycle.wheel(1)
        precondition(cycle.next() == 1600)
        print("Packet, DPI list, wheel and cycle tests passed.")
    }
}
