"""zerorpc 的替身 —— App 内**不需要** OCR 独立进程。

⚠ 本文件位于 app 源根且包名就是 `zerorpc`，会**遮蔽**将来若真 `pip install zerorpc` 的包
（sys.path 优先）。若哪天真要在 App 内用真 zerorpc，**先删本文件**再装包，
否则报错会指向这里的 RuntimeError，而不是「包缺失」。

为什么要有这个文件（BG-72）：
`module/ocr/rpc.py` 顶部有 `import zerorpc`，而 `module/ocr/models.py` 又从
`module.ocr.rpc` 导入 `ModelProxy`，于是 `base_ocr` → `models` → `rpc` 整条链
都因为缺 `zerorpc` 而 import 失败。

但 `zerorpc` 的**真正调用**全在函数体内（`rpc.py:115` 的 `zerorpc.Server(...)`
与 `ModelProxy.__init__` 里的 `zerorpc.Client()`），`ModelProxy` 也不继承它。
在 APK 里我们走**进程内** OCR 调用（TextSystem 直接用），永远不走 RPC 那条路。

所以这里只提供「能 import」的最小面：**一旦真的被实例化就抛错**，
把「误走 RPC 路径」变成一次明确失败，而不是静默地用坏。
"""

_MESSAGE = (
    'zerorpc 在 Android APK 内不可用：本仓 OCR 走进程内调用（ppocronnx/TextSystem），'
    '不启用 OCR 独立进程 + RPC 这条路（见 BG-72）。'
)


class _Unavailable(object):
    def __init__(self, *args, **kwargs):
        raise RuntimeError(_MESSAGE)


# rpc.py 只在这两处用到名字，其余属性一律走 __getattr__ 拦下
Server = _Unavailable
Client = _Unavailable


def __getattr__(name):
    raise AttributeError('zerorpc 替身未实现 %r：%s' % (name, _MESSAGE))
