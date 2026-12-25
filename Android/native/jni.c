#include <jni.h>
#include <stdint.h>
#include <string.h>
extern char *rex_request(const char *,const char *,int32_t,double,int32_t,int32_t);
extern void rex_release(char *);
JNIEXPORT jbyteArray JNICALL Java_com_sanlibrk_rexandteddy_MainActivity_nativeRequest(JNIEnv *env,jclass cls,jstring cmd,jstring arg,jint n,jdouble elapsed,jint held,jint taps) {
    (void)cls;
    const char *command=(*env)->GetStringUTFChars(env,cmd,0);
    const char *argument=(*env)->GetStringUTFChars(env,arg,0);
    if(!command || !argument) { if(command) (*env)->ReleaseStringUTFChars(env,cmd,command); if(argument) (*env)->ReleaseStringUTFChars(env,arg,argument); return NULL; }
    char *result=rex_request(command,argument,n,elapsed,held,taps);
    (*env)->ReleaseStringUTFChars(env,cmd,command); (*env)->ReleaseStringUTFChars(env,arg,argument);
    if(!result)return NULL;
    size_t length=strlen(result);
    jbyteArray bytes=(*env)->NewByteArray(env,(jsize)length);
    if(bytes)(*env)->SetByteArrayRegion(env,bytes,0,(jsize)length,(const jbyte *)result);
    rex_release(result);return bytes;
}
