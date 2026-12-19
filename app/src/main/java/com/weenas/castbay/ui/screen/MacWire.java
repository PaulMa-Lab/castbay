package com.weenas.castbay.ui.screen;

import java.io.*;
import java.net.*;
import java.security.*;
import java.security.cert.*;
import javax.crypto.*;
import javax.net.ssl.*;
import java.nio.charset.StandardCharsets;

final class MacWire {
    private static String hex(byte[] bytes) {
        StringBuilder s = new StringBuilder();
        for (byte b : bytes) {
            s.append(Character.forDigit((b & 255) >> 4,16));
            s.append(Character.forDigit(b & 15,16));
        }
        return s.toString();
    }
    private static String line(InputStream in) throws IOException {
        StringBuilder s = new StringBuilder();
        while (s.length()<100) {
            int c=in.read();
            if(c==10) return s.toString();
            if(c<32 || c>126) throw new IOException("Bad response");
            s.append((char)c);
        }
        throw new IOException("Response too long");
    }
    static String request(byte[] der,String host,int port,String code,byte[] newKey,SecretKey key) throws Exception {
        KeyStore trust=KeyStore.getInstance(KeyStore.getDefaultType());
        trust.load(null,null);
        X509Certificate leaf=(X509Certificate)CertificateFactory.getInstance("X.509")
                .generateCertificate(new ByteArrayInputStream(der));
        trust.setCertificateEntry("mini",leaf);
        TrustManagerFactory tm=TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm());
        tm.init(trust);
        SSLContext tls=SSLContext.getInstance("TLS");
        tls.init(null,tm.getTrustManagers(),null);
        try (Socket raw=new Socket()) {
            raw.connect(new InetSocketAddress(host,port),3500);
            raw.setSoTimeout(10000);
            try (SSLSocket s=(SSLSocket)tls.getSocketFactory().createSocket(raw,host,port,true)) {
                s.setSoTimeout(10000);
                s.startHandshake();
                leaf.checkValidity();
                if(!MessageDigest.isEqual(der,s.getSession().getPeerCertificates()[0].getEncoded()))
                    throw new SSLPeerUnverifiedException("Wrong Mac");
                String challenge=line(s.getInputStream());
                if (!challenge.matches("[0-9a-f]{64}")) throw new IOException("Bad challenge");
                String request;
                if(code!=null) {
                    if(!code.matches("[0-9]{6}") || newKey.length!=32) throw new IllegalArgumentException();
                    request="PAIR "+code+" "+hex(newKey);
                } else {
                    Mac mac=Mac.getInstance("HmacSHA256");
                    mac.init(key);
                    request="CAST "+hex(mac.doFinal(("cast-v1:"+challenge).getBytes(StandardCharsets.US_ASCII)));
                }
                s.getOutputStream().write((request+"\n").getBytes(StandardCharsets.US_ASCII));
                s.getOutputStream().flush();
                return line(s.getInputStream());
            }
        }
    }
}
