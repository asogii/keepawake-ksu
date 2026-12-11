import java.lang.reflect.Method;

public final class WakeHold implements Runnable {
    private static Object ipm;
    private static Object token;

    public static void main(String[] args) throws Exception {
        int flags = args.length > 0 ? Integer.parseInt(args[0]) : 6; // 6=SCREEN_DIM, 10=SCREEN_BRIGHT
        String tag = args.length > 1 ? args[1] : "keepawake:dim";

        Class<?> binderCls = Class.forName("android.os.Binder");
        Class<?> iBinderCls = Class.forName("android.os.IBinder");
        Class<?> smCls = Class.forName("android.os.ServiceManager");
        Class<?> stubCls = Class.forName("android.os.IPowerManager$Stub");

        token = binderCls.getConstructor().newInstance();
        Object svc = smCls.getMethod("getService", String.class).invoke(null, "power");
        if (svc == null) {
            throw new IllegalStateException("power service unavailable");
        }
        ipm = stubCls.getMethod("asInterface", iBinderCls).invoke(null, svc);

        int uid = ((Integer) Class.forName("android.os.Process")
                .getMethod("myUid").invoke(null)).intValue();
        String pkg = (uid == 0) ? "root" : (uid == 2000 ? "com.android.shell" : "android");

        Method acquire = null;
        for (Method m : ipm.getClass().getMethods()) {
            if (!"acquireWakeLock".equals(m.getName())) continue;
            Class<?>[] p = m.getParameterTypes();
            if (p.length >= 4 && iBinderCls.isAssignableFrom(p[0])
                    && p[1] == int.class && p[2] == String.class && p[3] == String.class) {
                acquire = m;
                break;
            }
        }
        if (acquire == null) {
            throw new NoSuchMethodException("IPowerManager.acquireWakeLock not found");
        }

        Class<?>[] pts = acquire.getParameterTypes();
        Object[] callArgs = new Object[pts.length];
        callArgs[0] = token;
        callArgs[1] = Integer.valueOf(flags);
        callArgs[2] = tag;
        callArgs[3] = pkg;
        for (int i = 4; i < pts.length; i++) {
            if (pts[i] == int.class) {
                callArgs[i] = Integer.valueOf(0); // Display.DEFAULT_DISPLAY
            } else if (pts[i] == boolean.class) {
                callArgs[i] = Boolean.FALSE;
            } else {
                callArgs[i] = null; // WorkSource, historyTag, IWakeLockCallback
            }
        }

        acquire.invoke(ipm, callArgs);
        Runtime.getRuntime().addShutdownHook(new Thread(new WakeHold()));

        // 纯阻塞挂起，零轮询、零 CPU；被 kill 后 Binder DeathRecipient 立即回收锁
        final Object park = new Object();
        synchronized (park) {
            park.wait();
        }
    }

    public void run() {
        release();
    }

    private static synchronized void release() {
        if (ipm == null || token == null) return;
        try {
            Class<?> iBinderCls = Class.forName("android.os.IBinder");
            ipm.getClass().getMethod("releaseWakeLock", iBinderCls, int.class)
                    .invoke(ipm, token, Integer.valueOf(0));
        } catch (Throwable ignored) {
        } finally {
            token = null;
        }
    }
}
