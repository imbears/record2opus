//
//  Models.swift
//  demo_av
//
//  Created by imbears on 2026/4/27.
//

import Foundation

struct Session: Codable {
    let session_id: String
    let transport: String
    let type: String
    let version: Int
}

struct AudioInfo: Codable {
    let channels: Int
    let format: String
    let frame_duration: Int
    let sample_rate: Int
}



struct HelloInfo: Codable {
    let payload: Payload
    let session_id: String
    let type: String
}

struct Payload: Codable {
    let id: Int
    let jsonrpc: String
    let method: String
    let params: PayloadParams
}

struct PayloadParams: Codable {
    let capabilities: Capabilities
    let clientInfo: ClientInfo
    let protocolVersion: String
}

struct Capabilities: Codable {
    let roots: Roots
    let sampling: Sampling
    let vision: MVision
}

struct Roots: Codable {
    let listChanged: Bool
}

struct Sampling: Codable {
    
}

struct MVision: Codable {
    let token: String
    let url: URL
}

struct ClientInfo: Codable {
    let name: String
    let version: String
}
