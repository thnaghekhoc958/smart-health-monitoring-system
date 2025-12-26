const functions = require('firebase-functions');
const admin = require('firebase-admin');
admin.initializeApp();

exports.accessSharedReport = functions.https.onRequest(async (req, res) => {
  const reportId = req.query.id;

  if (!reportId) {
    return res.status(400).send('Missing report ID');
  }

  try {
    const db = admin.firestore();
    const reportRef = db.collection('shared_reports').doc(reportId);
    
    // Run transaction to ensure atomicity
    const result = await db.runTransaction(async (t) => {
      const doc = await t.get(reportRef);

      if (!doc.exists) {
        throw new Error('Report not found');
      }

      const data = doc.data();

      if (data.used) {
        throw new Error('Link already used');
      }

      const now = admin.firestore.Timestamp.now();
      if (data.expiresAt && data.expiresAt < now) {
        throw new Error('Link expired');
      }

      // Mark as used
      t.update(reportRef, { used: true, accessedAt: now });

      return data.reportUrl;
    });

    // Redirect to the PDF URL (which should be a long-lived download URL or Signed URL)
    // Since we stored the downloadURL in Firestore, we redirect to it.
    return res.redirect(302, result);

  } catch (error) {
    console.error('Error accessing report:', error);
    if (error.message === 'Report not found') {
      return res.status(404).send('Report not found');
    } else if (error.message === 'Link already used' || error.message === 'Link expired') {
      return res.status(410).send('This link has expired or has already been used.');
    }
    return res.status(500).send('Internal Server Error');
  }
});
