//
//  ProxySupport.swift
//  mtsk
//
//  Created by Codex on 2026/5/6.
//

import Foundation

/// Provides proxy configuration for URLSession
enum ProxySupport {
    /// Creates a proxy configuration dictionary for URLSession
    static func proxyDictionary(for config: ProxyConfig) -> [String: Any]? {
        guard let hostAndPort = config.hostAndPort else { return nil }

        switch config.type {
        case .http, .https:
            return [
                "HTTPEnable": true,
                "HTTPProxy": hostAndPort.host,
                "HTTPPort": hostAndPort.port,
                "HTTPSEnable": true,
                "HTTPSProxy": hostAndPort.host,
                "HTTPSPort": hostAndPort.port
            ]
        case .socks5:
            return [
                "SOCKSEnable": true,
                "SOCKSProxy": hostAndPort.host,
                "SOCKSPort": hostAndPort.port
            ]
        }
    }

    /// Creates a URLSessionConfiguration with proxy settings
    static func configure(_ configuration: URLSessionConfiguration, with proxy: ProxyConfig?) {
        guard let proxy = proxy, let dict = proxyDictionary(for: proxy) else { return }
        configuration.setValue(dict, forKey: "connectionProxyDictionary")
    }
}

/// Creates a URLSession with proxy support
final class ProxiedURLSession {
    private let configuration: URLSessionConfiguration
    private let proxy: ProxyConfig?

    init(proxy: ProxyConfig? = nil) {
        self.proxy = proxy
        self.configuration = URLSessionConfiguration.default
        self.configuration.timeoutIntervalForRequest = 30
        self.configuration.timeoutIntervalForResource = 60
        self.configuration.waitsForConnectivity = true
        ProxySupport.configure(self.configuration, with: proxy)
    }

    /// Creates a data task with proxy support
    func dataTask(with request: URLRequest, completionHandler: @escaping (Data?, URLResponse?, Error?) -> Void) -> URLSessionDataTask {
        let session: URLSession
        if let proxy = proxy {
            session = URLSession(configuration: configuration, delegate: ProxySessionDelegate(proxy: proxy), delegateQueue: nil)
        } else {
            session = URLSession(configuration: configuration)
        }
        return session.dataTask(with: request, completionHandler: completionHandler)
    }
}

/// Delegate to handle authentication challenges from proxy
private final class ProxySessionDelegate: NSObject, URLSessionDataDelegate {
    private let proxy: ProxyConfig

    init(proxy: ProxyConfig) {
        self.proxy = proxy
        super.init()
    }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        // Handle proxy authentication if needed
        guard proxy.hostAndPort != nil else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        let protectionSpace = challenge.protectionSpace
        if protectionSpace.authenticationMethod == NSURLAuthenticationMethodHTTPBasic ||
           protectionSpace.authenticationMethod == NSURLAuthenticationMethodHTTPDigest ||
           protectionSpace.authenticationMethod == NSURLAuthenticationMethodNTLM {
            // Check if we have credentials in the proxy URL
            if let url = proxy.proxyURL,
               let user = url.user,
               let password = url.password {
                let credential = URLCredential(user: user, password: password, persistence: .forSession)
                completionHandler(.useCredential, credential)
                return
            }
        }

        completionHandler(.performDefaultHandling, nil)
    }
}