package com.weenas.castbay.ui.screen;

import java.io.*;
import java.net.*;
import java.security.*;
import java.security.cert.*;
import javax.crypto.*;
import javax.net.ssl.*;
import java.nio.charset.StandardCharsets;

final class MacConnect {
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
    static String request(String fingerprint,String receiver64,String host,int port,String code,byte[] newKey,SecretKey key) throws Exception {
        X509TrustManager trust = new X509TrustManager() {
            public X509Certificate[] getAcceptedIssuers() { return new X509Certificate[0]; }
            public void checkClientTrusted(X509Certificate[] chain,String type) throws CertificateException {
                throw new CertificateException("Not a server");
            }
            public void checkServerTrusted(X509Certificate[] chain,String type) throws CertificateException {
                if (chain == null || chain.length == 0) throw new CertificateException("Missing certificate");
                chain[0].checkValidity();
                try {
                    if (!fingerprint.equals(hex(MessageDigest.getInstance("SHA-256").digest(chain[0].getEncoded()))))
                        throw new CertificateException("Wrong Mac");
                } catch (NoSuchAlgorithmException e) { throw new CertificateException(e); }
            }
        };
        SSLContext tls=SSLContext.getInstance("TLS");
        tls.init(null,new TrustManager[]{trust},null);
        try (Socket raw=new Socket()) {
            raw.connect(new InetSocketAddress(host,port),3500);
            raw.setSoTimeout(10000);
            try (SSLSocket s=(SSLSocket)tls.getSocketFactory().createSocket(raw,host,port,true)) {
                s.setSoTimeout(10000);
                s.startHandshake();

                if (!fingerprint.equals(hex(MessageDigest.getInstance("SHA-256").digest(s.getSession().getPeerCertificates()[0].getEncoded()))))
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
                    request="CAST "+hex(mac.doFinal(("cast-v2:"+challenge+":"+receiver64).getBytes(StandardCharsets.US_ASCII)))+" "+receiver64;
                }
                s.getOutputStream().write((request+"\n").getBytes(StandardCharsets.US_ASCII));
                s.getOutputStream().flush();
                return line(s.getInputStream());
            }
        }
    }
}
