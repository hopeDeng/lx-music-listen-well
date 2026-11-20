import XCTest
@testable import LxMusic

final class LxmcCodecTests: XCTestCase {
  func testGzipRoundTrip() throws {
    let original = Data("hello 洛雪".utf8)
    let gz = try LxGzip.compress(original)
    XCTAssertEqual(gz.prefix(2), Data([0x1f, 0x8b]))   // gzip magic
    XCTAssertEqual(try LxGzip.decompress(gz), original)
  }

  func testEncodeDecodePart() throws {
    let list = LxmcList(id: "userlist_1", name: "我的列表", source: nil, sourceListId: nil, locationUpdateTime: nil,
      list: [MusicInfo(id: "kw1", name: "歌", singer: "歌手", source: "kw", interval: "03:55", albumName: "专辑", picUrl: nil, meta: ["songId": .string("1")])])
    let data = try LxmcCodec.encodePart(list)
    let back = try LxmcCodec.decode(data)
    guard case .part(let p) = back else { return XCTFail("not part") }
    XCTAssertEqual(p.name, "我的列表")
    XCTAssertEqual(p.list.first?.name, "歌")
    XCTAssertEqual(p.list.first?.meta["songId"]?.stringValue, "1")
  }

  func testEncodeAll() throws {
    let a = LxmcList(id: "default", name: "试听列表", source: nil, sourceListId: nil, locationUpdateTime: nil, list: [])
    let data = try LxmcCodec.encodeAll([a])
    let back = try LxmcCodec.decode(data)
    guard case .all(let lists) = back else { return XCTFail("not all") }
    XCTAssertEqual(lists.first?.id, "default")
  }

  func testPlainJSONImport() throws {
    let json = #"{"type":"playListPart_v2","data":{"id":"x","name":"n","list":[]}}"#
    let back = try LxmcCodec.decode(Data(json.utf8))
    guard case .part(let p) = back else { return XCTFail() }
    XCTAssertEqual(p.id, "x")
  }

  /// Android/node 风格 gzip 产物（zlib.gzipSync(JSON.stringify({type:'playListPart_v2',data:{id:'x',name:'n',list:[]}}))）
  func testNodeGzipInterop() throws {
    // 样本由 node zlib.gzipSync(JSON.stringify({type:'playListPart_v2',data:{id:'x',name:'n',list:[]}})) 生成
    let sample = "H4sIAAAAAAAAE6tWKqksSFWyUirISaz0ySwuCUgsKokvM1LSUUpJLElUsqpWykxRslKqUNJRykvMBanMU9JRysksLlGyio6trQUACAyE4UEAAAA="
    let gz = try XCTUnwrap(Data(base64Encoded: sample))
    let back = try LxmcCodec.decode(gz)
    guard case .part(let p) = back else { return XCTFail("not part") }
    XCTAssertEqual(p.id, "x")
    XCTAssertEqual(p.name, "n")
    XCTAssertEqual(p.list.count, 0)
  }
}