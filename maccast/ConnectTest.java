package com.weenas.castbay.ui.screen;
import java.security.SecureRandom;
import javax.crypto.spec.SecretKeySpec;
public class ConnectTest {
    public static void main(String[] args) throws Exception {
        int port = Integer.parseInt(args[0]);
        String fp = args[1];
        byte[] raw = new byte[32];
        new SecureRandom().nextBytes(raw);
        SecretKeySpec key = new SecretKeySpec(raw,"HmacSHA256");
        String tv = java.util.Base64.getEncoder().encodeToString("映湾投屏 (TV)".getBytes("UTF-8"));
        try {
            MacConnect.request("00",tv,"127.0.0.1",port,null,null,key);
            throw new AssertionError("wrong certificate accepted");
        } catch (javax.net.ssl.SSLException expected) { }
        String[] events = {
            MacConnect.request(fp,tv,"127.0.0.1",port,null,null,key),
            MacConnect.request(fp,tv,"127.0.0.1",port,"123456",raw,null),
            MacConnect.request(fp,tv,"127.0.0.1",port,"123456",raw,null),
            MacConnect.request(fp,tv,"127.0.0.1",port,null,null,new SecretKeySpec(new byte[32],"HmacSHA256")),
            MacConnect.request(fp,tv,"127.0.0.1",port,null,null,key)
        };
        System.out.println(String.join(",",events));
        if (!String.join(",",events).equals("AUTH,PAIRED,CODE,AUTH,ACCEPTED")) throw new AssertionError();
    }
}
