// Đăng nhập Google cho bản Flutter Web — giống hệt panelforge-fe (src/config/firebase.ts):
// Firebase Auth signInWithPopup → Firebase ID token → POST /api/auth/external-login.
// Popup đi qua authDomain của Firebase nên không cần đăng ký origin (cổng) trong Google Cloud.
// Dart gọi qua `window.pfFirebaseGoogleSignIn()` (lib/services/firebase_google_auth_web.dart).
(function () {
  const FIREBASE_VERSION = '12.19.0';
  const firebaseConfig = {
    apiKey: 'AIzaSyBkGqAD_U1zbqAEuKOPGmoN7nnVmR172FA',
    authDomain: 'panel-forge-f84db.firebaseapp.com',
    projectId: 'panel-forge-f84db',
    storageBucket: 'panel-forge-f84db.appspot.com',
    messagingSenderId: '499981361521',
    appId: '1:499981361521:web:176e85f6ca619134c596d0',
  };

  let authPromise = null;

  function getFirebaseAuth() {
    if (!authPromise) {
      authPromise = Promise.all([
        import(`https://www.gstatic.com/firebasejs/${FIREBASE_VERSION}/firebase-app.js`),
        import(`https://www.gstatic.com/firebasejs/${FIREBASE_VERSION}/firebase-auth.js`),
      ]).then(([appMod, authMod]) => {
        const app = appMod.getApps().length ? appMod.getApp() : appMod.initializeApp(firebaseConfig);
        return { auth: authMod.getAuth(app), authMod };
      });
      authPromise.catch(() => {
        authPromise = null; // cho phép thử lại nếu tải SDK lỗi (mất mạng)
      });
    }
    return authPromise;
  }

  /// Trả về Firebase ID token, hoặc null nếu người dùng đóng popup.
  window.pfFirebaseGoogleSignIn = async function () {
    const { auth, authMod } = await getFirebaseAuth();
    try {
      const result = await authMod.signInWithPopup(auth, new authMod.GoogleAuthProvider());
      return await result.user.getIdToken();
    } catch (err) {
      const code = err && err.code;
      if (code === 'auth/popup-closed-by-user' || code === 'auth/cancelled-popup-request') {
        return null;
      }
      const messages = {
        'auth/popup-blocked':
          'Trình duyệt đã chặn cửa sổ đăng nhập Google. Hãy cho phép cửa sổ bật lên (popup) rồi thử lại.',
        'auth/network-request-failed': 'Không có kết nối mạng. Vui lòng thử lại.',
        'auth/unauthorized-domain':
          'Tên miền này chưa được phép đăng nhập Google (Firebase → Authentication → Authorized domains).',
        'auth/account-exists-with-different-credential':
          'Email này đã đăng ký bằng phương thức khác. Hãy đăng nhập bằng email và mật khẩu.',
      };
      throw new Error(messages[code] || (err && err.message) || 'Đăng nhập Google thất bại.');
    }
  };

  /// Đăng xuất phiên Firebase trên trình duyệt (gọi khi đăng xuất PanelForge).
  window.pfFirebaseSignOut = async function () {
    if (!authPromise) return;
    try {
      const { auth, authMod } = await authPromise;
      await authMod.signOut(auth);
    } catch (_) {}
  };
})();
