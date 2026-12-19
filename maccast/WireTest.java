package com.weenas.castbay.ui.screen;
import java.nio.file.*;
import java.security.SecureRandom;
import javax.crypto.spec.SecretKeySpec;
public class WireTest {
    public static void main(String[] args) throws Exception {
        byte[] der=Files.readAllBytes(Paths.get(args[1]));
        int port=Integer.parseInt(args[0]);
        byte[] raw=new byte[32]; new SecureRandom().nextBytes(raw);
        SecretKeySpec key=new SecretKeySpec(raw,"HmacSHA256");
        String[] actual={
            MacWire.request(der,"127.0.0.1",port,null,null,key),
            MacWire.request(der,"127.0.0.1",port,"123456",raw,null),
            MacWire.request(der,"127.0.0.1",port,"123456",raw,null),
            MacWire.request(der,"127.0.0.1",port,null,null,new SecretKeySpec(new byte[32],"HmacSHA256")),
            MacWire.request(der,"127.0.0.1",port,null,null,key),
            MacWire.request(der,"127.0.0.1",port,null,null,key)
        };
        if (!String.join(",",actual).equals("AUTH,PAIRED,CODE,AUTH,ACCEPTED,BUSY"))throw new AssertionError();
    }
}
