package com.footylore.app

import androidx.core.content.FileProvider

// Paylaşım kartının PNG'sini Instagram'a açan FileProvider (AndroidManifest.xml, authority com.footylore.app.paylasim).
// Kendi sınıfı var: share_plus'ın FileProvider'ıyla manifest birleştirmede çakışmasın.
class PaylasimDosyaSaglayici : FileProvider()
