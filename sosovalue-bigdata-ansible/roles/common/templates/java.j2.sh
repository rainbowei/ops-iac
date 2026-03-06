# 【JAVA】 环境变量配置
export JAVA_HOME={{ BASE }}/softs/java
export CLASSPATH=.:$JAVA_HOME/lib:$JAVA_HOME/lib/tools.jar:{{ BASE }}/tools/drivers
export LD_LIBRARY_PATH=$JAVA_HOME/jre/lib/{{ ARCH }}/server:$LD_LIBRARY_PATH
export PATH=$JAVA_HOME/bin:$PATH
