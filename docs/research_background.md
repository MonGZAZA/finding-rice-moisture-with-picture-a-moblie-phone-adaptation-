# Research background

MoistureMate adapts color-based rice-paddy moisture estimation into a phone workflow.
The original research and its lightbox dataset are maintained in the
[Python research repository](https://github.com/MonGZAZA/Rice-Moisture-Predict-via-Color).
This app adds on-device foreground segmentation, phone image handling, a periodic
camera meter, local history, and an illustrative price calculation.

The mobile estimator uses a separate, simplified three-feature Lab equation. It
is not the research repository's 38-feature OLS model. Research test metrics must
not be presented as validation of the phone app, its segmentation model, or its
performance under arbitrary lighting and phone cameras.

## Citation

If you use this application or our research, please cite:

```bibtex
@inproceedings{pothidang2025rice,
  author    = {Pothidang, Kirati and Bunseng, Ritchanon and Suansawan, Waiyawat},
  title     = {Developing Prediction Model for Estimating Moisture of Rice Paddy using Correlation Between Color Values of Rice Paddy and Moisture Content},
  booktitle = {Proceedings of the International Joint Symposium on Artificial Intelligence and Natural Language Processing (iSAI-NLP 2025)},
  year      = {2025},
  publisher = {IEEE},
  url       = {https://ieeexplore.ieee.org/document/11320486}
}
```

## Acknowledgments

We thank **Mr. Jirakoon Erbim** (Department of Mathematics, Princess Chulabhorn Science High School Phetchaburi) for his mentorship and **Mr. Nat Satapanapitakkit** of **Poonsin Thai Ricemill** (Suphanburi, Thailand) for providing the rice paddy samples.
